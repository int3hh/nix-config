{ lib, ... }:

{
  # install.sh generates hardware-configuration.nix on the target machine.
  # Optional so the untouched tree still evaluates as a pre-install check.
  imports = lib.optional (builtins.pathExists ./hardware-configuration.nix) ./hardware-configuration.nix
  ++ [
    ./modules/identity.nix
    ./modules/hardware.nix
    ./modules/plymouth.nix
    ./modules/gnome.nix
    ./modules/networking.nix
    ./modules/killswitch.nix
    ./modules/user.nix
    ./modules/containers.nix
    ./modules/flatpak.nix
    ./modules/appimage.nix
    ./modules/virtualisation.nix
    ./modules/disko.nix
    ./modules/memory.nix
    ./modules/hardening.nix
    ./modules/unfree.nix
    ./modules/littlesnitch.nix
    ./modules/shufflecake.nix
    ./modules/cli.nix
    ./modules/vscodium.nix
    ./modules/nixvim

    # microvm.nix, disabled in favour of Lima (see virtualisation.nix) but kept
    # on disk. Re-enable by uncommenting this one line; modules/microvms/
    # is untouched and still evaluates.
    #
    # Why it is off: `microvm.vms` with an inline `config` builds every guest
    # as part of the host system, so each nixos-rebuild produced the guests too
    # -- the sandbox runner closure alone measured 1.9 GB. Upstream warns about
    # this in its own docs. Lima builds nothing at rebuild time.
    #
    # The `microvm` flake input stays in flake.nix. It is unused while this is
    # commented out, costing only a lock entry, and removing it would make
    # re-enabling a two-file job instead of a one-line one.
    #
    # NOTE: this also stops creating ~/wrk/contained, which lived in
    # modules/microvms/default.nix. Say the word if you want that moved somewhere
    # neutral for Lima to mount.
    # ./modules/microvms
    ];

  # No sleep states at all. Hibernation is already impossible without disk
  # swap; this also stops suspend on a machine that runs VMs.
  systemd.sleep.settings.Sleep = {
    AllowSuspend = false;
    AllowHibernation = false;
    AllowHybridSleep = false;
    AllowSuspendThenHibernate = false;
  };

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  # No Secure Boot here (deliberately: not worth the upkeep), so the boot
  # menu is the one place someone at the keyboard could change the kernel
  # command line -- `init=/bin/sh` and the like. Root is LUKS so that yields
  # nothing readable, but there is no reason to leave the editor open.
  boot.loader.systemd-boot.editor = false;

  # Bounds how many kernels/initrds accumulate in the 1G ESP.
  boot.loader.systemd-boot.configurationLimit = 10;

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  # Everything comes from this flake's locked inputs; a channel would be a
  # second, unpinned nixpkgs that nothing here tracks or updates.
  nix.channel.enable = false;

  # command-not-found reads a channel-generated database; with channels gone
  # it would just error on every typo'd command. Drop the hook -- nix-locate
  # (from nix-index) is the flakes-world replacement if hints are missed.
  programs.command-not-found.enable = false;

  time.timeZone = "Europe/Bucharest";
  i18n.defaultLocale = "en_US.UTF-8";

  system.stateVersion = "26.05";
}
