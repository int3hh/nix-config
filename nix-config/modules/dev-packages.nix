{ pkgs, ... }:

# Imported by BOTH the host and the dev microVM.
#
# Packages only. Deliberately no `nix.*` settings, no services, no users: a
# shared module that carries nix.gc or auto-optimise-store into a guest is how
# a guest ends up garbage-collecting the host's shared /nix/store and
# corrupting it. Keep host-side behaviour in cli.nix, guest-side in
# microvms/, and let this file be a list and nothing else.
#
# Adding to this list is nearly free for the guest: the host store is shared
# read-only into the VM, so the closure is already there.

{
  environment.systemPackages = with pkgs; [
    # search / inspect
    bat
    fd
    ripgrep
    tree
    jq
    htop
    eza

    # fetch / serve
    curl
    wget
    miniserve
    ffsend

    # git
    git
    gh
    lazygit
    delta
    git-cliff
    forgejo-cli

    # languages / runtimes
    python3
    uv
    nodejs_22
    pnpm

    # build / misc
    just
    unzip

    # agents & code search
    goose-cli
    opencode
    codespelunker
  ];
}
