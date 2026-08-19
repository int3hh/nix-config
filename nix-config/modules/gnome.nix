{ lib, pkgs, ... }:

let
  wallpaper-uri = "file://${../files/wallpapers/wallpaper1.jpeg}";

  extensions = with pkgs.gnomeExtensions; [
    dash-to-dock
    vitals
    tiling-shell
  ];
in
{
  services.xserver.enable = true;

  # Applies to GDM and the console; the GNOME session itself reads the
  # input-sources dconf key below.
  services.xserver.xkb.layout = "us,ro";

  services.desktopManager.gnome.enable = true;
  services.displayManager.gdm.enable = true;

  services.xserver.excludePackages = [ pkgs.xterm ];

  environment.gnome.excludePackages = with pkgs; [
    orca
    gnome-console
    gnome-tour
    gnome-user-docs
    yelp
    epiphany
    gnome-connections
    gnome-music
    decibels
    showtime
    gnome-maps
    gnome-weather
    gnome-contacts
    gnome-calendar
    gnome-clocks
    gnome-characters
    gnome-logs
    gnome-font-viewer
    simple-scan
    snapshot
  ];

  # GNOME enables this by default; the dconf location toggle below only hides
  # it from the UI, the daemon keeps running unless disabled here.
  services.geoclue2.enable = false;

  # The GNOME module mkDefault-enables all of these. None are wanted on a
  # single-user privacy machine: each is a daemon that listens, indexes or
  # syncs, and the excludePackages list above does not turn services off.
  services.gnome = {
    # RDP/VNC server. Nothing remote-controls this machine.
    gnome-remote-desktop.enable = false;
    # Cloud account sync (Google/Microsoft/Nextcloud). Not used.
    gnome-online-accounts.enable = false;
    # evolution-data-server is NOT here: the GNOME module sets it
    # unconditionally (no mkDefault) because gnome-shell itself uses it for
    # the top-bar calendar. Forcing it off means mkForce against upstream.
    #
    # File-content indexer (ex tracker-miners) and its database. Reads every
    # file in $HOME to power desktop search.
    localsearch.enable = false;
    tinysparql.enable = false;
    # WebDAV "Public" folder sharing.
    gnome-user-share.enable = false;
    # DLNA/UPnP media server.
    rygel.enable = false;
    # First-login wizard; the account is fully declared in user.nix.
    gnome-initial-setup.enable = false;
  };

  # Second DLNA/UPnP media server the GNOME module turns on (dleyna-server +
  # dleyna-renderer). Same reasoning as rygel.
  services.dleyna.enable = false;

  # GDM would try to suspend an idle login screen; configuration.nix forbids
  # every sleep state, so this only produces a refused request in the log.
  services.displayManager.gdm.autoSuspend = false;

  environment.systemPackages = extensions ++ [
    pkgs.ptyxis
    # GLib launches Terminal=true .desktop files by searching a hardcoded list:
    # xdg-terminal-exec, kgx, gnome-terminal, mate-terminal, xfce4-terminal,
    # tilix, konsole, nxterm, color-xterm, rxvt, dtterm, xterm. Ptyxis is on
    # none of them, and we exclude gnome-console (kgx) and xterm -- so anything
    # wanting a terminal, distrobox exports included, fails with
    # "Unable to find terminal required for application". xdg-terminal-exec is
    # first in that list and resolves to whatever the list below names.
    pkgs.xdg-terminal-exec
  ];

  environment.etc."xdg/xdg-terminals.list".text = ''
    org.gnome.Ptyxis.desktop
  '';

  # `eza --icons` (the ls alias in cli.nix) and starship's git symbols draw
  # Nerd Font glyphs. Without a Nerd Font installed they render as tofu boxes.
  # The "Mono" family is the terminal one: its icons are single-width, so
  # columns stay aligned.
  fonts.packages = [ pkgs.nerd-fonts.jetbrains-mono ];

  programs.dconf.enable = true;

  programs.dconf.profiles.user.databases = [
    {
      settings = {
        "org/gnome/shell" = {
          disable-user-extensions = false;
          enabled-extensions = map (e: e.extensionUuid) extensions;
        };

        "org/gnome/shell/extensions/tilingshell" = {
          enable-autotiling = false;
          layouts-json = ''[{"id":"Layout 1","tiles":[{"x":0,"y":0,"width":0.22,"height":0.5,"groups":[1,2]},{"x":0,"y":0.5,"width":0.22,"height":0.5,"groups":[1,2]},{"x":0.22,"y":0,"width":0.56,"height":1,"groups":[2,3]},{"x":0.78,"y":0,"width":0.22,"height":0.5,"groups":[3,4]},{"x":0.78,"y":0.5,"width":0.22,"height":0.5,"groups":[3,4]}]},{"id":"Layout 2","tiles":[{"x":0,"y":0,"width":0.22,"height":1,"groups":[1]},{"x":0.22,"y":0,"width":0.56,"height":1,"groups":[1,2]},{"x":0.78,"y":0,"width":0.22,"height":1,"groups":[2]}]},{"id":"Layout 3","tiles":[{"x":0,"y":0,"width":0.33,"height":1,"groups":[1]},{"x":0.33,"y":0,"width":0.67,"height":1,"groups":[1]}]},{"id":"Layout 4","tiles":[{"x":0,"y":0,"width":0.67,"height":1,"groups":[1]},{"x":0.67,"y":0,"width":0.33,"height":1,"groups":[1]}]},{"id":"169729","tiles":[{"x":0,"y":0,"width":0.5,"height":1,"groups":[1]},{"x":0.5,"y":0,"width":0.4999999999999999,"height":1,"groups":[1]}]},{"id":"239283","tiles":[{"x":0,"y":0,"width":0.5,"height":1,"groups":[1]},{"x":0.5,"y":0,"width":0.49999999999999967,"height":0.5,"groups":[2,1]},{"x":0.5,"y":0.5,"width":0.49999999999999967,"height":0.49999999999999956,"groups":[2,1]}]},{"id":"326315","tiles":[{"x":0,"y":0,"width":0.5,"height":0.5,"groups":[1,2]},{"x":0.5,"y":0,"width":0.4999999999999999,"height":0.5,"groups":[3,1]},{"x":0,"y":0.5,"width":0.5,"height":0.5,"groups":[2,1]},{"x":0.5,"y":0.5,"width":0.4999999999999999,"height":0.5,"groups":[3,1]}]}]'';
          selected-layouts = [ [ "239283" ] [ "239283" ] ];
        };

        # Defaults to 'suspend' after 900s idle; systemd would refuse it, so
        # stop GNOME asking in the first place.
        "org/gnome/settings-daemon/plugins/power" = {
          sleep-inactive-ac-type = "nothing";
          sleep-inactive-battery-type = "nothing";
        };

        # en_US.UTF-8 defaults the clock to 12h with AM/PM; this overrides it
        # without changing the locale.
        "org/gnome/desktop/interface" = {
          clock-format = "24h";
          # Defaults to true; the date is still one click away in the calendar.
          clock-show-date = false;
          # Replaces the Adwaita Mono 11 default. Ptyxis follows this when its
          # "Use system font" option is on.
          monospace-font-name = "JetBrainsMono Nerd Font Mono 11";
        };

        "org/gnome/desktop/input-sources" = {
          sources = [
            (lib.gvariant.mkTuple [ "xkb" "us" ])
            (lib.gvariant.mkTuple [ "xkb" "ro" ])
          ];
        };

        "org/gnome/desktop/background" = {
          color-shading-type = "solid";
          picture-options = "zoom";
          picture-uri = wallpaper-uri;
          picture-uri-dark = wallpaper-uri;
        };

        "org/gnome/desktop/screensaver" = {
          color-shading-type = "solid";
          picture-options = "zoom";
          picture-uri = wallpaper-uri;
          # Stated rather than left to defaults, so a stray Settings click
          # cannot silently leave an unlocked session behind. Lock the moment
          # the screen blanks.
          lock-enabled = true;
          lock-delay = lib.gvariant.mkUint32 0;
        };

        # Blank (and therefore lock, per lock-delay above) after 5 minutes idle.
        "org/gnome/desktop/session" = {
          idle-delay = lib.gvariant.mkUint32 300;
        };

        # Notification bodies (Signal messages, calendar titles) stay off the
        # lock screen.
        "org/gnome/desktop/notifications" = {
          show-in-lock-screen = false;
        };

        # Activities search queries every installed app's search provider;
        # keep it to apps and files only.
        "org/gnome/desktop/search-providers" = {
          disable-external = true;
        };

        "org/gnome/desktop/privacy" = {
          report-technical-problems = false;
          send-software-usage-stats = false;
          remember-recent-files = false;
          remove-old-trash-files = true;
          remove-old-temp-files = true;
          old-files-age = lib.gvariant.mkUint32 7;
        };

        "org/gnome/system/location" = {
          enabled = false;
        };
      };
    }
  ];
}
