{ config, ... }:

# Identity comes from config.local (modules/identity.nix), which reads
# local.nix -- or the example fallback -- exactly once for the whole tree.

{
  networking.hostName = config.local.hostname;

  # The config is the source of truth: `passwd` changes are reverted on the
  # next rebuild. A wrong hash here means no login, so verify before install.
  users.mutableUsers = false;

  users.users.${config.local.username} = {
    isNormalUser = true;
    description = config.local.fullName;
    home = "/home/${config.local.username}";

    # Pinned rather than left to activation. microvms/ needs a concrete uid
    # at eval time to build virtiofsd's --translate-uid for the shared work
    # directory, and an auto-assigned uid is null until the system is running.
    # 1000 is what the first normal user would have been given anyway.
    uid = 1000;

    extraGroups = [
      "wheel"
      "networkmanager"
      # Without this, virt-manager cannot reach qemu:///system.
      "libvirtd"
    ];

    # Written by install.sh as `mkpasswd -m yescrypt > this file`, so the hash
    # stays out of the Nix store and out of this repo. A missing file only
    # warns during activation and leaves the account with no password, so
    # install.sh must create it before nixos-install runs.
    hashedPasswordFile = "/etc/nixos-secret/password.hash";
  };

  # No direct root login; administration goes through wheel + sudo.
  users.users.root.hashedPassword = "!";

  # The behavioural git config lives in cli.nix; these merge.
  programs.git.config.user = {
    name = config.local.gitName;
    email = config.local.gitEmail;
    signingkey = "~/.ssh/id_ed25519.pub";
  };
}
