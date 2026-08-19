{ pkgs, ... }:

{
  # Lima. Deliberately just a package: there is no NixOS module and none is
  # needed. It is a user-level tool -- state lives in ~/.lima, VMs run as you,
  # and limactl is wrapped with qemu on PATH so nothing else has to be
  # installed. /dev/kvm is mode 0666 via systemd's own udev rules, so no group
  # membership is required either.
  #
  #   limactl start --name=dev template://fedora
  #   limactl shell dev
  #   limactl stop dev && limactl delete dev
  #
  # Read the two defaults before trusting it with anything: Lima's stock
  # templates mount your entire home directory into the guest read-only, and
  # /tmp/lima writable. Override `mounts:` in the YAML unless that is what you
  # want.
  environment.systemPackages = [ pkgs.lima ];

  # OVMF/UEFI firmware needs no option any more -- every image shipped with
  # QEMU is exposed by default, and setting the old qemu.ovmf submodule now
  # fails an assertion. There is no edk2-ovmf package to add here (that is the
  # Fedora name for the same blobs): the libvirtd module symlinks
  # /run/libvirt/nix-ovmf from ${qemu}/share/qemu/firmware/*.json, and qemu
  # builds with install-blobs on, so edk2-x86_64-secure-code.fd -- the
  # Secure Boot capable image, features secure-boot + requires-smm -- is
  # among them. Guests here can therefore run Secure Boot, and unlike the
  # Fedora images these vars start with no keys enrolled, so a guest is in
  # Setup Mode from the first boot -- relevant only to guests; this host runs
  # without Secure Boot, see README.
  #
  # Check after install:  ls /run/libvirt/nix-ovmf/
  # It is also what virt-manager's Firmware dropdown reads.
  #
  # None of this applies to *this* machine's own firmware when it is itself a
  # VM -- that comes from the host (Fedora: edk2-ovmf) and is picked when the
  # VM is created.
  virtualisation.libvirtd = {
    enable = true;

    # Emulated TPM 2.0, required by Windows 11 guests.
    qemu.swtpm.enable = true;
  };

  # Installs virt-manager and points it at qemu:///system via dconf.
  programs.virt-manager.enable = true;

  # setuid-style helper (cap_fowner) letting unprivileged users pass host USB
  # devices into guests. Note this grants arbitrary USB device access.
  virtualisation.spiceUSBRedirection.enable = true;
}
