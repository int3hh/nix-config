# NOT a NixOS module -- a builder. Takes one guest's spec (see ./guests.nix)
# and returns the NixOS module for it. Every VM is identical apart from the
# four identifiers in that spec.
#
# The whole guest exists to do four things:
#
#   1. run flakes, so a project can bring its own toolchain
#   2. reach the work directory shared from the host
#   3. take an ssh connection with TCP forwarding
#   4. run podman and distrobox
#
# Nothing else belongs here. A VM that needs more gets it through `imports` in
# its own spec -- environment.systemPackages and microvm.volumes are list
# options, so extra tools and extra storage merge in from there without this
# file growing a parameter for every one-off.
#
# Declaring a VM's dev tools that way is also the fast path, not just the tidy
# one: they land in that VM's system closure, which is already in the host
# store and is registered in the guest's Nix db at every boot. Nothing is
# downloaded and nothing is copied. See writableStoreOverlay below for why
# `nix develop` is not free in the same way.

{
  name,
  cid,
  mac,
  machineId,
  sshPort,
  # Host-side paths, supplied by ./default.nix.
  sharedDir,
  hostUid,
  hostGid,
  hostPubKey,
  imports ? [ ],
}:

# A function module rather than a bare attrset, so `pkgs` is the guest's own
# instance instead of the host's closed over from the calling module.
{ pkgs, ... }:

{
  inherit imports;

  system.stateVersion = "26.05";
  networking.hostName = name;
  networking.firewall.enable = true;

  microvm = {
    hypervisor = "qemu";
    vcpu = 4;
    mem = 4096;

    # A fixed dummy, per VM. This one value becomes three things at once:
    # /etc/machine-id, networking.hostId (its first 8 hex digits), and the
    # SMBIOS type=1 system UUID qemu reports to the guest.
    #
    # What it replaces matters more than what it is. microvm.nix's default is
    # not merely stable, it is *globally predictable*:
    # sha256("microvm.nix:" + hostName) sliced into UUID shape -- a VM named
    # "dev" gets f2cb0bed-e473-7cfc-7e90-a83bdd82933c on every machine on earth
    # running this microvm.nix, derived from a name nobody treats as a secret.
    # A deliberate dummy carries no information about this host.
    #
    # Must not be the all-zero UUID: systemd rejects a null machine-id and
    # would fall back to generating one.
    inherit machineId;

    shares = [
      # readOnly is NOT the default. Without it virtiofsd exports the host's
      # store writable and a guest can `mount -o remount,rw` and corrupt it --
      # the /nix/.ro-store mount is otherwise `defaults`, not `ro`, despite the
      # name.
      #
      # Note what this costs, in upstream's own words: microvm.nix isolates the
      # store to just the guest's closure "until you mount the host's
      # /nix/store as a share". With this share the guest can read everything
      # in the host's store. Kept because building the guest without it means
      # refetching the world; drop it (and this VM gets its own store image) if
      # a guest should not see the host's.
      {
        source = "/nix/store";
        mountPoint = "/nix/.ro-store";
        tag = "ro-store";
        proto = "virtiofs";
        readOnly = true;
      }
      # Work lives here, on the host, so a VM can be thrown away without
      # taking your projects with it and the same checkout is reachable from
      # every VM and from the host. This IS a write path from the guest into
      # your home directory -- the one thing the volumes deliberately avoid --
      # so it is a single named folder and nothing wider.
      #
      # Mount an encrypted shufflecake container at this path on the host when
      # the work needs it; the guest sees whatever is mounted there, and
      # nothing in the guest config has to change.
      #
      # posixAcl must be off to use the translation below (it would otherwise
      # pass --posix-acl --xattr). Without translation every file the guest
      # creates would be root-owned on the host, because virtiofsd runs as
      # root -- microvm.nix sets User= on microvm@ and microvm-set-booted@ but
      # NOT on microvm-virtiofsd@. This maps the guest's root, the only account
      # in these VMs, onto you.
      {
        source = sharedDir;
        mountPoint = "/contained";
        tag = "contained";
        proto = "virtiofs";
        posixAcl = false;
        extraArgs = [
          "--translate-uid"
          "guest:0:${toString hostUid}:1"
          "--translate-gid"
          "guest:0:${toString hostGid}:1"
        ];
      }
    ];

    # Machine state only -- your work is on the /contained share, not in here,
    # so any of these images can be deleted and rebuilt without losing
    # anything you wrote. Sparse: the size is a ceiling, not an allocation.
    # ~19 GB total per VM.
    volumes = [
      # podman's overlay driver needs a real block device -- overlayfs cannot
      # use a virtiofs share as an upperdir. Distro images are the bulk of a
      # VM's disk, hence the largest share of the budget.
      {
        image = "${name}-containers.img";
        mountPoint = "/var/lib/containers";
        size = 10240;
      }
      # Where `nix build` / `nix develop` closures land. Must be a volume
      # rather than the tmpfs root, or every closure lives in RAM. microvm.nix
      # marks it neededForBoot automatically because the mountPoint matches
      # writableStoreOverlay.
      {
        image = "${name}-nix.img";
        mountPoint = "/nix/.rw-store";
        size = 8192;
      }
      # / is tmpfs, so /etc/ssh is RAM and sshd would regenerate its host keys
      # on every boot -- which is why ssh screams about a changed host key
      # after each restart.
      {
        image = "${name}-persist.img";
        mountPoint = "/persist";
        size = 512;
      }
    ];

    # Without this /nix/store is a read-only bind of the host's and anything
    # that builds or fetches -- `nix develop` included -- fails.
    #
    # Know what it does NOT buy you. /nix/var/nix/db is on the tmpfs root, so
    # the database dies at every shutdown while the files stay on the volume.
    # At boot microvm.nix re-registers only this guest's own system closure
    # (`nix-store --load-db < $regInfo/registration`). Anything a project flake
    # pulled in is "not valid" again, and Nix does not re-verify an invalid
    # path that happens to be on disk -- it deletes it and re-extracts.
    #
    # So `nix develop` re-downloads after every restart, and on overlayfs each
    # re-fetch also writes a private copy of something already free in the
    # lower layer. That is what fills this volume, and recreating -nix.img is
    # the reset.
    #
    # The way out is not to rely on it: tools declared in a VM's own `imports`
    # are part of its system closure, which lives in the host store (lower
    # layer, no copy) and IS registered at boot. Those cost nothing and are
    # instant. Keep `nix develop` for the occasional project-specific thing.
    writableStoreOverlay = "/nix/.rw-store";

    # qemu user-mode networking: outbound NAT only, no tap device and no bridge
    # onto the host LAN, so nothing in here reaches the rest of the network.
    # Also keeps it clear of the nftables killswitch. The MAC and the guest
    # hostname stay inside qemu's userspace stack and never touch the wire.
    interfaces = [
      {
        type = "user";
        id = "vm-${name}";
        inherit mac;
      }
    ];

    # Host<->guest channel for waypipe. CIDs 0-2 are reserved.
    vsock.cid = cid;

    # How your ssh key gets in. qemu hands the file to the guest as
    # -fw_cfg name=opt/io.systemd.credentials/ssh.authorized_keys.root, PID 1
    # imports it into /run/credentials/@system, and the tmpfiles rule below
    # writes it to /root/.ssh/authorized_keys. Read at VM start, so rotating
    # the host key needs no rebuild -- only a restart.
    #
    # This replaced a virtiofs share plus a per-VM systemd service that copied
    # the key into it. qemu is the only hypervisor implementing this; the
    # others throw.
    #
    # It does mean the key goes in verbatim, comment included, so the guest
    # learns the `user@host` that ssh-keygen wrote there. Stripping it would
    # need a generated file, which is the service this just deleted.
    credentialFiles."ssh.authorized_keys.root" = hostPubKey;

    # Requirement 3. host.address matters: the default "" binds the forward on
    # every interface, so loopback is what keeps the VM off the network.
    forwardPorts = [
      {
        from = "host";
        host.address = "127.0.0.1";
        host.port = sshPort;
        guest.port = 22;
        proto = "tcp";
      }
    ];
  };

  # Requirement 4. Nested virtualisation is not needed -- these are containers,
  # not VMs. distrobox lets a VM pull whatever distro it wants (apt, dnf,
  # pacman) instead of depending on the host's package set; it shells out to
  # podman and uses --network host, which inside a microVM is the VM's own
  # namespace, so containers get the VM's NAT'd network and nothing reaches the
  # host LAN. Both run rootful: the VM boundary is the isolation, not the
  # container, and a second account in here would add config without adding a
  # boundary.
  virtualisation.podman.enable = true;

  # The floor, not a toolchain. Project tools come from that project's flake --
  # git because flakes need it, vim to edit before direnv has loaded anything,
  # waypipe to forward a GUI app to the host over vsock.
  environment.systemPackages = [
    pkgs.git
    pkgs.vim
    pkgs.distrobox
    pkgs.waypipe
  ];

  # Requirement 1, the ergonomic half: `nix develop` on every cd, which is the
  # point of per-project flakes.
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

  # Already the defaults, but pinned explicitly and deliberately: a guest that
  # garbage-collects against a shared host store deletes paths the host still
  # needs, corrupting it.
  nix.gc.automatic = false;
  nix.optimise.automatic = false;
  nix.settings.auto-optimise-store = false;

  # Requirement 3. Reachable on 127.0.0.1:<sshPort> from the host only, keys
  # only -- there are no passwords on these machines at all.
  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "prohibit-password";

      # Explicitly required. VSCodium's open-remote-ssh (see ../vscodium.nix)
      # reaches the server it installs here over an ssh direct-tcpip channel,
      # and its enableDynamicForwarding default puts `ssh -D` on top of that;
      # without forwarding the connection hangs after the server starts rather
      # than failing outright. Already OpenSSH's compiled-in default and NixOS
      # does not override it -- verified with `sshd -T` -- but stated so a
      # later hardening pass has to delete a line with a reason on it.
      AllowTcpForwarding = true;
    };
    # On the persistent volume, not tmpfs /etc/ssh. sshd's pre-start mkdir -p's
    # the parent and generates them on first boot only.
    hostKeys = [
      {
        path = "/persist/ssh/ssh_host_ed25519_key";
        type = "ed25519";
      }
      {
        path = "/persist/ssh/ssh_host_rsa_key";
        type = "rsa";
        bits = 4096;
      }
    ];
  };

  # Materialises the credential above into sshd's default location. `f^` means
  # "contents from this credential"; it is a no-op when the credential is
  # absent, so a VM started before the host key exists boots keyless rather
  # than failing. NixOS does not ship systemd's own provision.conf, which has
  # exactly these lines -- its tmpfiles whitelist omits it -- so they are
  # stated here. /root is tmpfs, hence recreated every boot.
  systemd.tmpfiles.rules = [
    "d  /root/.ssh 0700 root root -"
    "f^ /root/.ssh/authorized_keys 0600 root root - ssh.authorized_keys.root"
  ];

  # Console fallback via `microvm -r <name>`, which needs no keys at all.
  services.getty.autologinUser = "root";

  # Foreign prebuilt binaries -- which is a fair description of what turns up
  # in a VM like this -- need /lib64/ld-linux-x86-64.so.2, which no NixOS has.
  # nix-ld provides it via environment.ldso, as a tmpfiles L+ rule so it
  # survives the tmpfs root, and its default library set covers the usual
  # suspects (libstdc++ through stdenv.cc.cc, zlib). open-remote-ssh's server
  # is the concrete case.
  programs.nix-ld.enable = true;
}
