{ lib, ... }:

let
  # VPN endpoint IPs, as literals. Hostnames cannot be used: DNS is itself
  # blocked while the tunnel is down, so a name would never resolve.
  # Empty list leaves the killswitch inert -- see `enabled` below.
  vpnServers = [
  ];

  # Reachable directly, outside the tunnel. Keep these tight: anything listed
  # here is traffic that deliberately bypasses the VPN.
  lanNets = [
    "192.168.0.0/16"
    "10.0.2.0/24"
    "10.77.0.0/24"
    "10.88.0.0/24"
  ];

  tunIface = "tun*";

  # Host-side bridges of the local virtualisation stacks. Guests on these
  # talk to the *host* for DHCP (dnsmasq on virbr0), DNS (dnsmasq /
  # aardvark-dns) and anything else the host serves them, and that traffic
  # arrives on the input hook with the bridge as iifname. Not the physical
  # NIC, not the tunnel -- so without an explicit accept the input chain's
  # policy drop eats every guest DHCP request and every guest DNS query the
  # moment this table loads, and every VM and container loses networking
  # while the killswitch is up.
  #
  #   virbr*   libvirt (default network is virbr0)
  #   podman*  netavark bridges for rootful podman networks (podman0, ...)
  #
  # Traffic *from* guests *to the internet* is a different hook (forward)
  # and stays tunnel-only below. This only lets them reach the host.
  # microvm.nix guests and Lima use qemu user-mode networking and never
  # appear as an interface, so they need nothing here.
  bridgeIfaces = [
    "virbr*"
    "podman*"
  ];

  enabled = vpnServers != [ ];
  set = xs: "{ ${lib.concatStringsSep ", " xs} }";
in
{
  networking.nftables = lib.mkIf enabled {
    enable = true;

    # `tables` rather than `ruleset`: setting `ruleset` flips flushRuleset to
    # true by default, which wipes the nixos-fw table along with everything
    # else. This form deletes and recreates only our own table.
    tables.killswitch = {
      family = "inet";
      content = ''
        chain input {
          type filter hook input priority 0; policy drop;

          iifname "lo" accept
          ct state established,related accept
          ct state invalid drop

          # Without these, PMTU discovery black-holes and large transfers
          # hang once the tunnel's smaller MTU is in play.
          ip protocol icmp icmp type { destination-unreachable, time-exceeded, parameter-problem, echo-reply } accept
          ip6 nexthdr icmpv6 icmpv6 type { destination-unreachable, packet-too-big, time-exceeded, parameter-problem, nd-neighbor-solicit, nd-neighbor-advert, nd-router-advert } accept

          # DHCP replies arrive from the server's own address, which is not
          # necessarily inside lanNets.
          udp sport 67 udp dport 68 accept

          iifname "${tunIface}" accept
          ip saddr ${set vpnServers} accept

          # Guests reaching the host: DHCP, DNS, ssh into a VM's port
          # forward, etc. See bridgeIfaces.
          iifname ${set (map (i: "\"${i}\"") bridgeIfaces)} accept

          limit rate 5/minute log prefix "killswitch INPUT drop: "
        }

        chain output {
          type filter hook output priority 0; policy drop;

          oifname "lo" accept
          ct state established,related accept

          ip protocol icmp accept
          ip6 nexthdr icmpv6 accept

          udp sport 68 udp dport 67 accept

          oifname "${tunIface}" accept
          ip daddr ${set vpnServers} accept
          ip daddr ${set lanNets} accept

          limit rate 5/minute log prefix "killswitch OUTPUT drop: "
        }

        chain forward {
          type filter hook forward priority 0; policy drop;

          # Guest/container traffic may only ever leave through the tunnel.
          # Matching on source alone would accept it out the physical NIC.
          oifname "${tunIface}" accept
          iifname "${tunIface}" ct state established,related accept

          limit rate 5/minute log prefix "killswitch FORWARD drop: "
        }
      '';
    };
  };
}
