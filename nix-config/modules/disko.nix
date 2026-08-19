{ config, inputs, ... }:

{
  imports = [ inputs.disko.nixosModules.disko ];

  disko.devices.disk.main = {
    type = "disk";
    # Path under /dev/. disko type-checks that this is absolute.
    # Identity from modules/identity.nix.
    device = "/dev/${config.local.disk}";

    content = {
      type = "gpt";
      partitions = {
        # 1G, not the usual 512M: every NixOS generation keeps a kernel and
        # initrd here, and a full ESP breaks booting. See configurationLimit.
        ESP = {
          size = "1G";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [ "umask=0077" ];
          };
        };

        luks = {
          size = "100%";
          content = {
            type = "luks";
            name = "cryptroot";

            # No passwordFile/keyFile, so disko prompts interactively at
            # install time and the passphrase never touches disk.
            settings = {
              # Lets TRIM pass through dm-crypt to the SSD. This alone issues
              # nothing -- the fstrim timer below is what actually trims; see
              # there for the privacy cost.
              allowDiscards = true;
              bypassWorkqueues = true;
            };

            extraFormatArgs = [
              "--type luks2"
              "--cipher aes-xts-plain64"
              "--key-size 512"
              "--pbkdf argon2id"
              # Doubles the default KDF cost. Also doubles unlock time at
              # every boot -- drop to 2000 if that annoys you.
              "--iter-time 5000"
            ];

            content = {
              type = "btrfs";
              extraArgs = [ "-f" ];

              subvolumes = {
                "/root" = {
                  mountpoint = "/";
                  mountOptions = [
                    "compress=zstd"
                    "noatime"
                  ];
                };

                "/home" = {
                  mountpoint = "/home";
                  mountOptions = [
                    "compress=zstd"
                    "noatime"
                  ];
                };

                # Separate so it is never caught in a root snapshot; the store
                # is large and fully reproducible.
                "/nix" = {
                  mountpoint = "/nix";
                  mountOptions = [
                    "compress=zstd"
                    "noatime"
                  ];
                };

                # Copy-on-write fragments VM images badly. nodatacow also
                # disables compression and checksums here, which is the right
                # trade for qcow2 files.
                "/vm" = {
                  mountpoint = "/var/lib/libvirt/images";
                  mountOptions = [
                    "nodatacow"
                    "noatime"
                  ];
                };

                # No disk swap: 128G of RAM plus zram covers it, and omitting
                # it also makes hibernation impossible, which is intended.
              };
            };
          };
        };
      };
    };
  };

  # Periodic TRIM, weekly (the unit's default). Without this allowDiscards
  # above is inert: no subvolume mounts with `discard`, so the SSD is never
  # told which blocks are free, and its garbage collection degrades into
  # slower writes and extra wear as the drive fills. Batched fstrim rather
  # than the `discard` mount option because per-delete discards stall btrfs
  # and NVMe queues; one pass a week is what every distro ships.
  #
  # The privacy cost, stated plainly: trimmed blocks read back as zeros
  # through the LUKS layer, so an adversary with the raw disk learns which
  # sectors are unused -- the filesystem's fill pattern and roughly how much
  # data exists, not any content. That is the accepted trade on every
  # encrypted-SSD laptop; the alternative is a drive that gets slower every
  # month. Revisit only if the threat model includes hiding *how much* is
  # stored, which is what shufflecake.nix is for.
  #
  # `fstrim -a` covers every mounted filesystem, so all btrfs subvolumes and
  # the ESP are done in one pass. `--quiet-unsupported` (the NixOS default)
  # keeps it silent about tmpfs and friends.
  services.fstrim.enable = true;
}
