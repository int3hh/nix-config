{ lib, pkgs, ... }:

let
  flatpaks = [
    "com.github.skylot.jadx"
    "com.usebruno.Bruno"
    "de.haeckerfelix.Fragments"
    "io.dbeaver.DBeaverCommunity"
    "io.github.peazip.PeaZip"
    "io.github.ungoogled_software.ungoogled_chromium"
    "io.gitlab.librewolf-community"
    "net.mullvad.MullvadBrowser"
    "org.geany.Geany"
    "org.gimp.GIMP"
    "org.gnome.Extensions"
    "org.keepassxc.KeePassXC"
    "org.libreoffice.LibreOffice"
    "org.signal.Signal"
    "org.tenacityaudio.Tenacity"
    "io.github.dvlv.boxbuddyrs"
  ];

  # Success marker. The hash of the app list is in the filename, so editing
  # the list above produces a different stamp and the unit runs once more --
  # a plain fixed path would mean added apps silently never install.
  stamp =
    "/var/lib/flatpak-provision."
    + builtins.substring 0 16 (builtins.hashString "sha256" (lib.concatStringsSep "," flatpaks));
in
{
  services.flatpak.enable = true;

  # NixOS has no declarative option for remotes or installed flatpaks, so both
  # are done imperatively. Runs at most once per app list: the stamp condition
  # skips the unit entirely after a clean run, and ExecStartPost only fires
  # when the script exits 0 -- so a partial failure leaves no stamp and the
  # next boot retries. Driven by a timer rather than wantedBy so the first
  # run's multi-gigabyte download cannot delay reaching the login screen.
  # Updates are not this service's job -- run `flatpak update` when you want.
  systemd.services.flatpak-provision = {
    description = "Add Flathub and install the declared flatpaks";
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    path = [ pkgs.flatpak ];

    unitConfig.ConditionPathExists = "!${stamp}";

    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      # Only reached when the script succeeded. Drops stamps from earlier app
      # lists so they do not pile up.
      ExecStartPost = pkgs.writeShellScript "flatpak-provision-stamp" ''
        rm -f /var/lib/flatpak-provision.*
        touch ${stamp}
      '';
    };

    script = ''
      flatpak remote-add --if-not-exists flathub \
        https://dl.flathub.org/repo/flathub.flatpakrepo

      rc=0
      for app in ${lib.concatStringsSep " " flatpaks}; do
        flatpak info --system "$app" >/dev/null 2>&1 && continue
        flatpak install --system -y --noninteractive flathub "$app" || {
          echo "flatpak-provision: failed for $app" >&2
          rc=1
        }
      done
      exit $rc
    '';
  };

  systemd.timers.flatpak-provision = {
    wantedBy = [ "timers.target" ];
    timerConfig.OnBootSec = "3min";
  };
}
