{ lib, ... }:

# Per-machine identity, read exactly once for the whole tree. user.nix and
# disko.nix used to each import local.nix with a copy of this fallback; one
# of them forgetting to follow the other's edit would silently disagree
# about who the machine is.
#
# NOTE the filename: it must not be modules/local.nix, because the
# .gitignore pattern `local.nix` matches at any depth and would hide the
# module from the flake in a git checkout.
#
# local.nix is gitignored; if it is absent the example is used so a fresh
# clone still evaluates as a check. If this ever boots with the hostname
# "nixos" and the user "changeme", the fallback is what you are seeing --
# in a git checkout that means local.nix exists but is not staged
# (`git add -f local.nix`).

let
  local =
    if builtins.pathExists ../local.nix then import ../local.nix else import ../local.nix.example;
in
{
  options.local = lib.mkOption {
    type = lib.types.attrsOf lib.types.str;
    readOnly = true;
    description = "Fields from local.nix (see local.nix.example).";
  };

  config.local = local;
}
