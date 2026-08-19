{ lib, ... }:

# The ONE place unfree packages are allowed, and it has to be the only one.
#
# `nixpkgs.config` is a plain attrs option: its merge function is a shallow
# left-to-right `//`, not a proper option merge. Two modules each defining
# `allowUnfreePredicate` therefore do not conflict and do not error -- one
# silently wins and the other's package is refused at eval time with a message
# that points at the package, not at the clobbering. Verified against this
# flake's nixpkgs: two predicates, no warning, first one wins.
#
# So every unfree package in this config gets named here instead.

let
  allowed = [
    # eBPF firewall, vendor binary from obdev.at. See littlesnitch.nix.
    "littlesnitch"

    # Disk encryption, in cli.nix. Dual-licensed Apache 2.0 AND TrueCrypt
    # License 3.0; nixpkgs flags the package unfree solely for the latter.
    # Unlike littlesnitch this is not a vendor blob -- it builds from
    # published source -- but the predicate matches on name either way.
    "veracrypt"
  ];
in
{
  nixpkgs.config.allowUnfreePredicate = pkg: builtins.elem (lib.getName pkg) allowed;
}
