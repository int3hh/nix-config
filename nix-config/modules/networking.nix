{ pkgs, ... }:

{
  networking.networkmanager = {
    enable = true;

    # NetworkManager ships no VPN support of its own; each protocol is a
    # separate plugin providing both the service and the GNOME Settings UI.
    # WireGuard needs nothing here -- NM supports it natively.
    plugins = [ pkgs.networkmanager-openvpn ];

    # stubby owns resolv.conf; NetworkManager must not touch it
    dns = "none";

    ethernet.macAddress = "stable";
    wifi.macAddress = "stable";

    connectionConfig = {
      "connection.stable-id" = "\${NETWORK_SSID}";
      "ipv4.dhcp-client-id" = "mac";
      "ipv4.dhcp-send-hostname" = false;
      "ipv6.dhcp-duid" = "ll";
      "ipv6.dhcp-send-hostname" = false;
      "ipv6.ip6-privacy" = 2;
    };
  };

  # GNOME enables this by default. Nothing here uses mDNS (no CUPS, nssmdns
  # off), so it is a listening daemon and an open UDP 5353 for no gain.
  services.avahi.enable = false;

  services.resolved.enable = false;

  networking.nameservers = [
    "127.0.0.1"
    "::1"
  ];

  services.stubby = {
    enable = true;

    settings = pkgs.stubby.passthru.settingsExample // {
      upstream_recursive_servers = [
        {
          address_data = "9.9.9.9";
          tls_auth_name = "dns.quad9.net";
        }
        {
          address_data = "149.112.112.112";
          tls_auth_name = "dns.quad9.net";
        }
        {
          address_data = "2620:fe::fe";
          tls_auth_name = "dns.quad9.net";
        }
        {
          address_data = "1.1.1.1";
          tls_auth_name = "cloudflare-dns.com";
        }
        {
          address_data = "1.0.0.1";
          tls_auth_name = "cloudflare-dns.com";
        }
        {
          address_data = "2606:4700:4700::1111";
          tls_auth_name = "cloudflare-dns.com";
        }
      ];
    };
  };
}
