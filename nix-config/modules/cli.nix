{ pkgs, ... }:

# Extracted from the home-manager config. Everything here had a home-manager
# `programs.*` module; NixOS has system-level equivalents for all of it except
# gh's config file, noted below. Single-user machine, so system-wide is fine.
let
  # Not named `eza`: a let-binding would shadow pkgs.eza inside `with pkgs`.
  ezaCmd = "eza --icons=auto --git";
in
{
  # The portable half of the toolset lives in dev-packages.nix so the dev
  # microVM can import the same list.
  imports = [ ./dev-packages.nix ];

  environment.systemPackages = with pkgs; [
    # Host-only: needs a display or physical USB, useless in a headless guest.
    xsel
    android-tools
    exiftool

    # mkfs.ext4 and friends. NixOS only pulls e2fsprogs in via system.fsPackages
    # when an ext filesystem is declared, and disko.nix declares only btrfs and
    # vfat -- so formatting a spare disk or USB stick has no tooling otherwise.
    e2fsprogs

    # On-the-fly encrypted containers and volumes. Host-only in the strong
    # sense: it drives device-mapper and loop devices, so it is useless in a
    # guest even before the GUI is considered. Mounting needs root -- run it
    # under sudo, or let the GUI ask.
    #
    # Unfree (TrueCrypt License 3.0), so it is ALSO named in unfree.nix.
    # That file is the only place unfree is allowed; adding a package here
    # without adding it there fails at eval time.
    #
    # Keyfiles on a smartcard or security token would need services.pcscd,
    # which this config does not enable. Passphrases and file keyfiles are
    # unaffected. The mkfs.* helpers it shells out to when creating a volume
    # are already patched to nix store paths by the package.
    veracrypt
  ];

  environment.sessionVariables = {
    EDITOR = "nvim";
    PAGER = "less -R";
    GH_TELEMETRY = "disabled";
    # programs.gh.settings.editor has no system equivalent; this does the same.
    GH_EDITOR = "nvim";

    # consoledonottrack.com: the one variable a growing list of CLIs honour
    # (yarn, homebrew, turbo, nuxt, mkcert, prisma, ...). The rest below are
    # the big holdouts that insist on their own knob. All of them are opt-out
    # by default and phone home on first run otherwise. Harmless when the
    # tool is not installed.
    DO_NOT_TRACK = "1";
    DOTNET_CLI_TELEMETRY_OPTOUT = "1";
    NEXT_TELEMETRY_DISABLED = "1";
    ASTRO_TELEMETRY_DISABLED = "1";
    GATSBY_TELEMETRY_DISABLED = "1";
    STORYBOOK_DISABLE_TELEMETRY = "1";
    NUXT_TELEMETRY_DISABLED = "1";
    AZURE_CORE_COLLECT_TELEMETRY = "0";
    SAM_CLI_TELEMETRY = "0";
    POWERSHELL_TELEMETRY_OPTOUT = "1";
    HOMEBREW_NO_ANALYTICS = "1";
    CHECKPOINT_DISABLE = "1"; # HashiCorp tools' version/telemetry check
  };

  programs.zoxide.enable = true;
  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

  programs.fzf = {
    keybindings = true;
    fuzzyCompletion = true;
  };

  programs.starship = {
    enable = true;
    settings = {
      add_newline = true;
      character = {
        success_symbol = "[➜](bold green)";
        error_symbol = "✗";
      };
      directory = {
        truncate_to_repo = true;
        truncation_length = 2;
      };
      cmd_duration = {
        min_time = 10;
        format = "[$duration](bold yellow) ";
      };
      hostname.ssh_only = true;
      git_status.disabled = true;
      git_commit = {
        commit_hash_length = 4;
        tag_symbol = "🔖 ";
      };
      git_branch = {
        truncation_length = 32;
        truncation_symbol = "…";
        symbol = " ";
        format = "[\\($symbol$branch\\)]($style) ";
      };
    };
  };

  programs.bash = {
    shellAliases = {
      g = "git";
      gs = "git status -sb";
      gl = "git log --graph --pretty=format:'%Cred%h%Creset %s - %C(bold blue)%an%Creset %Cgreen(%cr)' --abbrev-commit";
      lg = "lazygit";
      gp = "git push";
      ".." = "cd ..";
      "..." = "cd ../..";
      myip = "curl -s ifconfig.me";
      ports = "ss -tulanp";

      # Throwaway dev database containers, mirrored verbatim from the Fedora
      # ~/.bashrc so the same command works on both machines. `--rm` means
      # the container is discarded on stop and only the bind-mounted
      # directory survives; `-d` detaches, so these print an ID and return.
      # Stop them with `podman stop mysql` / `podman stop postgres`.
      #
      # The volume paths are RELATIVE -- ./tools/... resolves against the
      # current directory, so run these from the project that owns the data,
      # not from $HOME. podman accepts relative volume paths; docker would
      # reject them.
      #
      # `:Z` is SELinux relabelling, carried over unchanged. It is inert
      # here: NixOS ships no SELinux policy, and podman's relabel step
      # returns early when SELinux is disabled. Kept only so the two
      # machines stay copy-paste identical.
      #
      # `-p` publishes on 0.0.0.0 with a trivial password, but the NixOS
      # firewall is on with no allowedTCPPorts, so nothing off-box reaches
      # 3306/5432. Opening either port would expose a password-"password"
      # database to the network.
      #
      # NOTE both shadow a real mysql/postgres client on PATH, exactly as on
      # Fedora. Neither client is installed in this config today.
      mysql = "podman run --rm -d  --name mysql -e MYSQL_ROOT_PASSWORD=password -p 3306:3306 -v ./tools/mysql:/var/lib/mysql:Z mysql:8.1";
      postgres = "podman run --rm -d  --name postgres -e POSTGRES_PASSWORD=password -p 5432:5432 -v ./tools/postgresw:/var/lib/postgresql/data:Z postgres:17";

      # programs.eza.enableBashIntegration
      ls = ezaCmd;
      ll = "${ezaCmd} -l";
      la = "${ezaCmd} -a";
      lla = "${ezaCmd} -la";
      lt = "${ezaCmd} --tree";
    };

    interactiveShellInit = ''
      mkcd() { mkdir -p "$1" && cd "$1"; }
      img2base64() {
        if [ -z "$1" ] || [ ! -f "$1" ]; then
          echo "Usage: img2base64 <file>" >&2
          return 1
        fi
        local uri="data:$(file --mime-type -b "$1");base64,$(base64 -w 0 "$1")"
        echo "$uri"
        if command -v wl-copy &>/dev/null; then
          echo -n "$uri" | wl-copy
          echo "(copied to clipboard)" >&2
        elif command -v xclip &>/dev/null; then
          echo -n "$uri" | xclip -selection clipboard
          echo "(copied to clipboard)" >&2
        fi
      }

      # Runtime override of the charge limit set by udev in hardware.nix.
      # Survives until the next power_supply udev event or a reboot, when the
      # rule's 75/80 comes back -- `bat-eco` just brings that forward.
      #
      # Order matters: the kernel rejects start > end with EINVAL, so raise
      # end before start and lower start before end.
      bat-full() {
        local b
        for b in /sys/class/power_supply/BAT*; do
          [ -e "$b/charge_control_end_threshold" ] || continue
          echo 100 | sudo tee "$b/charge_control_end_threshold" >/dev/null
          [ -e "$b/charge_control_start_threshold" ] \
            && echo 95 | sudo tee "$b/charge_control_start_threshold" >/dev/null
        done
        bat-limits
      }
      bat-eco() {
        sudo udevadm trigger --subsystem-match=power_supply
        bat-limits
      }
      bat-limits() {
        local b
        for b in /sys/class/power_supply/BAT*; do
          [ -e "$b/charge_control_end_threshold" ] || {
            echo "''${b##*/}: no charge_control_* -- platform driver does not expose it" >&2
            continue
          }
          printf '%s: start %s%%  end %s%%\n' "''${b##*/}" \
            "$(cat "$b/charge_control_start_threshold" 2>/dev/null || echo -)" \
            "$(cat "$b/charge_control_end_threshold")"
        done
      }
    '';
  };

  programs.git = {
    enable = true;
    config = {
      init.defaultBranch = "master";
      push.autoSetupRemote = true;

      # programs.delta.enableGitIntegration
      core.pager = "delta";
      interactive.diffFilter = "delta --color-only";
      delta = {
        navigate = true;
        diff-highlight = true;
      };

      # signing.format = "ssh" + signByDefault
      gpg.format = "ssh";
      commit.gpgsign = true;
    };
  };

  # Replaces home.activation.generateSshKey: make the signing key exist on a
  # fresh machine before the first commit.
  systemd.user.services.generate-ssh-key = {
    description = "Generate a default ed25519 SSH key if missing";
    wantedBy = [ "default.target" ];
    serviceConfig.Type = "oneshot";
    script = ''
      if [ ! -f "$HOME/.ssh/id_ed25519" ]; then
        mkdir -p "$HOME/.ssh"
        chmod 700 "$HOME/.ssh"
        ${pkgs.openssh}/bin/ssh-keygen -t ed25519 -N "" -f "$HOME/.ssh/id_ed25519"
      fi
    '';
  };
}
