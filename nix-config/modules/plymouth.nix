{ pkgs, ... }:

# Boot splash. Matters more here than on a normal machine: root is LUKS, so
# this screen is also where the passphrase gets typed. systemd-ask-password
# routes the prompt to plymouth (the NixOS module wires
# systemd-ask-password-plymouth into sysinit.target), and boot.initrd.systemd
# is already on, which is what makes that work.
#
# If plymouth ever fails to come up, press Esc during boot: that drops to the
# text console and the passphrase prompt still works there. The machine is
# never locked out by this file.

let
  # ../files/plymouth/clown-480.png is ../files/wallpapers/clown.png resized to
  # 375x480. The two-step plugin draws the watermark at native size -- it does
  # not scale -- and the 760x972 original would fill a 1080p screen top to
  # bottom and be clipped outright on a shorter panel.
  #
  # Committed pre-scaled rather than resized in a derivation. Doing it in nix
  # costs 219 MB and 91 store paths of imagemagick in the build closure, every
  # time anyone builds this config, to perform one resize that never changes.
  # Regenerate with:
  #
  #   nix run nixpkgs#imagemagick -- files/wallpapers/clown.png \
  #     -resize x480 PNG32:files/plymouth/clown-480.png
  #
  # The original stays alongside it, so the derived file is checkable.
  splash = ../files/plymouth/clown-480.png;

  theme = pkgs.runCommand "plymouth-clown-theme" { } ''
    d=$out/share/plymouth/themes/clown
    mkdir -p "$d"

    # Built on `two-step`, the same compiled plugin behind the stock spinner
    # and bgrt themes -- so the password dialog, progress bar and message
    # handling are upstream's, not hand-written plymouth script. Only the
    # artwork and the layout change. Borrow spinner's animation frames.
    cp ${pkgs.plymouth}/share/plymouth/themes/spinner/*.png "$d/"
    cp ${splash} "$d/watermark.png"
    cp ${themeConfig} "$d/clown.plymouth"
  '';

  # ImageDir must resolve at runtime, in two different worlds: the initrd,
  # where NixOS copies the theme to /etc/plymouth/themes/<name>, and the booted
  # system, where environment.etc puts it at the same path. A nix store path
  # would only work by accident of the store being in the initrd.
  themeConfig = pkgs.writeText "clown.plymouth" ''
    [Plymouth Theme]
    Name=Clown
    Description=It is what it is
    ModuleName=two-step

    [two-step]
    ImageDir=/etc/plymouth/themes/clown

    # DejaVu, not spinner's Cantarell: boot.plymouth.font is what actually
    # gets copied into the initrd and it defaults to DejaVuSans.
    Font=DejaVu Sans 12
    TitleFont=DejaVu Sans 24

    # Fractions of the screen. Clown high, passphrase prompt clear of it,
    # spinner at the bottom -- with a 480px image on a 1080p panel nothing
    # overlaps, and on anything taller the gaps only grow.
    WatermarkHorizontalAlignment=.5
    WatermarkVerticalAlignment=.4
    DialogHorizontalAlignment=.5
    DialogVerticalAlignment=.75
    TitleHorizontalAlignment=.5
    TitleVerticalAlignment=.75
    HorizontalAlignment=.5
    VerticalAlignment=.9

    Transition=none
    TransitionDuration=0.0
    BackgroundStartColor=0x000000
    BackgroundEndColor=0x000000
    ProgressBarBackgroundColor=0x606060
    ProgressBarForegroundColor=0xffffff
    MessageBelowAnimation=true

    [boot-up]
    UseEndAnimation=false

    [shutdown]
    UseEndAnimation=false

    [reboot]
    UseEndAnimation=false
  '';
in
{
  boot.plymouth = {
    enable = true;
    themePackages = [ theme ];
    theme = "clown";
  };

  # systemd in the initrd is what routes the LUKS passphrase prompt through
  # plymouth (see the header comment). Without it the prompt is a bare
  # console prompt underneath the splash, i.e. invisible. Stated in this file
  # because this file is what depends on it.
  boot.initrd.systemd.enable = true;

  # The module adds "splash" itself; "quiet" is what stops kernel messages
  # scribbling over the splash before plymouth takes the console. Esc still
  # reveals them at any point during boot, so nothing is lost when diagnosing.
  boot.kernelParams = [ "quiet" ];

  # Intel KMS in the initrd, so a display exists the moment plymouth starts.
  # Without it plymouth comes up before any DRM device and sits on
  # DeviceTimeout (8s by default) -- and the LUKS passphrase prompt lands
  # inside that window, which is the worst possible time to have no screen.
  # nixos-generate-config does not add this: it emits storage and USB modules
  # only.
  #
  # Change to "amdgpu" or "nouveau" if this ever runs on something else; a
  # module for absent hardware is a silent no-op, not an error.
  boot.initrd.kernelModules = [ "i915" ];
}
