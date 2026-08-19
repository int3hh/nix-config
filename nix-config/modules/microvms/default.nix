{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:

# Host side of the microVM setup. The guests themselves are split in two:
#
#   ./guests.nix  -- per-VM definitions, plain data
#   ./common.nix  -- everything every guest shares
#
# Nothing about an individual VM belongs in this file; it wires the two
# together and provides what only the host can.

let
  guests = import ./guests.nix;
  mkGuest = import ./common.nix;

  # Whoever the install-time user turns out to be.
  hostUser = lib.head (lib.attrNames (lib.filterAttrs (_: u: u.isNormalUser) config.users.users));
  hostHome = config.users.users.${hostUser}.home;
  hostGroup = config.users.users.${hostUser}.group;

  # virtiofsd runs as root and would otherwise create everything in the share
  # as root-owned on the host. These feed its --translate-uid/--translate-gid
  # so the guest's root maps onto you. user.nix pins the uid precisely so it is
  # knowable here at eval time rather than assigned during activation.
  hostUid = config.users.users.${hostUser}.uid;
  hostGid = config.users.groups.${hostGroup}.gid;

  # The one directory the VMs can write on the host. Point a mounted
  # shufflecake container at it when the work calls for that -- the guests see
  # whatever is mounted, and none of this config changes.
  sharedDir = "${hostHome}/wrk/contained";

  # Handed to each guest as a systemd credential, so ssh needs no second
  # keypair and no copy step. Only the public half ever leaves. cli.nix
  # generates it at first login; until then the guests simply have no key.
  hostPubKey = "${hostHome}/.ssh/id_ed25519.pub";
in
{
  imports = [ inputs.microvm.nixosModules.host ];

  # Host end of the Wayland proxy: runs `waypipe client` to put a guest's
  # windows on the GNOME session. The guest end is in ./common.nix.
  environment.systemPackages = [ pkgs.waypipe ];

  microvm.vms = lib.mapAttrs (name: spec: {
    config = mkGuest (
      spec
      // {
        inherit
          name
          sharedDir
          hostUid
          hostGid
          hostPubKey
          ;
      }
    );
  }) guests;

  # Create the share, owned by you, on every rebuild and every boot.
  #
  # An activation script rather than a systemd.tmpfiles rule, for three
  # reasons:
  #
  #  * It runs unconditionally on `nixos-rebuild switch`. tmpfiles only
  #    re-runs at switch time via systemd-tmpfiles-resetup, whose
  #    restartTriggers are the /etc/tmpfiles.d contents -- so a directory
  #    deleted by hand would not come back until the next boot.
  #  * systemd-tmpfiles sets SuccessExitStatus = "DATAERR CANTCREAT", so a
  #    failure to create is reported as success. Here a failure fails.
  #  * Activation runs before systemd, so this beats microvm.nix's own
  #    "10-microvm" tmpfiles rule by construction instead of by sorting a
  #    filename ahead of it. That rule creates share sources as microvm:kvm
  #    and uses ":" modifiers, meaning "only on creation" -- so whoever gets
  #    there first decides the owner, and it must be us.
  #
  # deps on "users" because ${hostHome} does not exist until the account does.
  # Existing directories are left alone: once a shufflecake container is
  # mounted at the share, its root is the container's, not ours to re-chmod.
  system.activationScripts.microvmSharedDir = {
    deps = [ "users" ];
    text = ''
      for d in "${hostHome}/wrk:0755" "${sharedDir}:0700"; do
        path="''${d%:*}"
        mode="''${d##*:}"
        if [ ! -d "$path" ]; then
          mkdir -p "$path"
          chown ${hostUser}:${hostGroup} "$path"
          chmod "$mode" "$path"
        fi
      done
    '';
  };

  # Declaring a VM autostarts it by default. autostart is a list option, so a
  # plain [ ] would concatenate rather than replace -- mkForce is required.
  microvm.autostart = lib.mkForce [ ];
}
