{ pkgs, ... }:

# Things hardware-configuration.nix would normally supply, stated explicitly
# because the generator only emits what it *detects*: run it inside a VM and
# you get neither of these, which is exactly what install.sh warned about.
#
# Both packages are licensed unfreeRedistributableFirmware, which nixpkgs
# treats as free -- so neither needs the allowUnfreePredicate widened.

{
  # Intel laptop. CPU errata fixes ship as microcode; without this every
  # kernel-side mitigation runs on a CPU that never got its own patches.
  # Harmless if the machine turns out to be AMD: an unused initrd blob.
  hardware.cpu.intel.updateMicrocode = true;

  # linux-firmware: wifi (iwlwifi), bluetooth and GPU blobs. Without it the
  # radios do not associate at all -- no wifi, no bluetooth, regardless of
  # what the desktop offers to configure.
  hardware.enableRedistributableFirmware = true;

  # GNOME already switches this on; stated here so the intent is visible next
  # to the firmware that makes it actually work.
  hardware.bluetooth.enable = true;
  # Radio off until toggled in Quick Settings. A powered adapter advertises a
  # trackable address to everything in range whether or not it is in use.
  hardware.bluetooth.powerOnBoot = false;

  # Battery charge limit. The machine lives on the charger, and a lithium
  # cell held at 100% is what wears it out fastest -- capping at 80% roughly
  # doubles cycle life at the cost of ~20% runtime on the rare unplugged day.
  #
  # Written through the kernel's generic power_supply sysfs attributes rather
  # than TLP: TLP would conflict with the power-profiles-daemon that GNOME
  # enables (the NixOS modules assert against running both), and the sysfs
  # knob is what TLP writes anyway. Whether the attribute exists depends on
  # the platform driver -- thinkpad_acpi, asus-wmi, dell-laptop, lg-laptop,
  # huawei-wmi, framework, system76-acpi and others expose it; check with
  #
  #   ls /sys/class/power_supply/BAT*/charge_control_*
  #
  # A udev rule rather than tmpfiles: it does not hardcode BAT0 vs BAT1, and
  # it re-fires on every "change" event, so the value survives a battery
  # hotplug or a firmware reset. Split into two rules, each matching on the
  # attribute existing (`=="?*"`), so a platform with only an end threshold
  # does not log an error for the missing start one.
  #
  # Start threshold 75: don't top up until it has drained below that, so the
  # charger is not cycling the cell between 79 and 80 all day. Bump both to
  # 100/95 the night before travelling; the change is one rebuild.
  services.udev.extraRules = ''
    SUBSYSTEM=="power_supply", ATTR{type}=="Battery", ATTR{charge_control_start_threshold}=="?*", ATTR{charge_control_start_threshold}="75"
    SUBSYSTEM=="power_supply", ATTR{type}=="Battery", ATTR{charge_control_end_threshold}=="?*", ATTR{charge_control_end_threshold}="80"
  '';

  # Firmware updates for the machine itself (UEFI, SSD, docks, peripherals):
  #   fwupdmgr refresh && fwupdmgr update
  # Writes the ESP that disko.nix provides; no reboot-looping magic.
  services.fwupd.enable = true;

  # Intel's thermal daemon. Splits the package power budget across cores
  # instead of letting the kernel's blunt passive trip points throttle the
  # whole CPU when one core spikes. Harmless if it does not recognise the
  # CPU: it exits.
  services.thermald.enable = true;

  # VAAPI driver for the iGPU (Broadwell and newer): hardware video decode
  # for host-native playback. Without it everything decodes in software.
  hardware.graphics.extraPackages = [ pkgs.intel-media-driver ];
}
