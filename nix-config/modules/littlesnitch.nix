{ inputs, lib, pkgs, ... }:

# Audited before adding: the derivation fetchurl's the vendor artifact from
# obdev.at with a pinned hash (verified to match the real download
# byte-for-byte), then only patchelfs it. The Arch .INSTALL hook shipped inside
# the package is never executed, and the upstream systemd unit is replaced by
# the module's own.
{
  # The flake's own nixosModule builds the package with *its* pkgs instance,
  # which never sees the predicate below -- `follows` shares the nixpkgs
  # source, not its config. So import the bare module and build the package
  # ourselves.
  imports = [ "${inputs.littlesnitch}/modules/littlesnitch.nix" ];

  # The unfree allowance for this package lives in unfree.nix. It must NOT be
  # redefined here: nixpkgs.config merges shallowly, so a second
  # allowUnfreePredicate anywhere in the tree silently replaces this one.

  services.littlesnitch = {
    enable = true;
    package = pkgs.callPackage "${inputs.littlesnitch}/pkgs/littlesnitch.nix" { };
  };

  systemd.services.littlesnitch = {
    # Manual start only: `systemctl start littlesnitch`.
    wantedBy = lib.mkForce [ ];

    # The flake ships a narrowed set which is missing what the daemon's own
    # capset() call needs, so it dies with "Error setting effective
    # capabilities". This is the full set from upstream's own unit.
    serviceConfig.CapabilityBoundingSet = lib.mkForce [
      "CAP_BPF"
      "CAP_DAC_READ_SEARCH"
      "CAP_NET_BIND_SERVICE"
      "CAP_PERFMON"
      "CAP_SETPCAP"
      "CAP_SYS_ADMIN"
      "CAP_SYS_RESOURCE"
      "CAP_SETUID"
      "CAP_SETGID"
    ];
  };
}
