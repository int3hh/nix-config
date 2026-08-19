{
  pkgs,
  lib,
  username,
  homeDirectory,
  stateVersion,
  kimi-code,
  ...
}: let
  localFile = ./local.nix;
  local =
    if builtins.pathExists localFile
    then import localFile
    else {};
in {
  nixpkgs.config.allowUnfree = true; # intelephense
  nixpkgs.overlays = [kimi-code.overlays.default];

  home.username = username;
  home.homeDirectory = homeDirectory;
  home.stateVersion = stateVersion;

  home.packages = with pkgs; [
    bat
    curl
    htop
    jq
    ripgrep
    tree
    unzip
    wget
    just
    exiftool
    android-tools
    uv
    fd
    goose-cli
    opencode
    kimi-code
    codespelunker
    forgejo-cli
    xsel
    miniserve
    ffsend
    python3
    nodejs_22 # provides node and npx
    pnpm
  ];

  programs.zoxide.enable = true;
  programs.zoxide.enableBashIntegration = true;

  programs.lazygit.enable = true;

  programs.ssh = {
    enable = true;

    # Upstream is removing the implicit defaults; pin them explicitly.
    enableDefaultConfig = false;

    settings."*" = {
      AddKeysToAgent = "yes";
      Compression = false;
      ControlMaster = "no";
      ControlPath = "~/.ssh/master-%r@%n:%p";
      ControlPersist = "no";
      ForwardAgent = false;
      HashKnownHosts = false;
      ServerAliveCountMax = 3;
      ServerAliveInterval = 60;
      UserKnownHostsFile = "~/.ssh/known_hosts";
    };
  };

  programs.fzf.enable = true;
  programs.fzf.enableBashIntegration = true;

  programs.eza.enable = true;
  programs.eza.enableBashIntegration = true;
  programs.eza.icons = "auto";
  programs.eza.git = true;

  # Diff highlighting
  programs.delta = {
    enable = true;
    enableGitIntegration = true;

    options = {
      diff-highlight = true;
    };
  };

  programs.direnv = {
    enable = true;
    enableBashIntegration = true;
    nix-direnv.enable = true;
  };

  home.sessionVariables = {
    EDITOR = "nvim";
    PAGER = "less -R";
    GH_TELEMETRY = "disabled";
  };

  programs.home-manager.enable = true;

  programs.starship = {
    enable = true;
    enableBashIntegration = true;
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
      hostname = { ssh_only = true; };
      git_status = { disabled = true; };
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
    enable = true;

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
    };

    initExtra = ''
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
    '';
  };

 # Git Cliff
  programs.git-cliff = {
    enable = true;
  };

 programs.gh = {
    enable = true;

    settings = {
      editor = "nvim";

      aliases = {
        co = "pr checkout";
      };
    };
  };

  programs.git = {
    enable = true;

    signing = {
      key = local.git.signingKey or null;
      signByDefault = (local.git.signingKey or null) != null;
      format = "ssh";
    };

    settings = {
      user = {
        name = local.git.name or "Jane Doe";
        email = local.git.email or "jane.doe@example.com";
      };

      init.defaultBranch = "master";
      push.autoSetupRemote = true;
    };
  };

  # Generate the default SSH key on activation if it doesn't exist yet,
  # so git signing works out of the box on a fresh machine.
  home.activation.generateSshKey = lib.hm.dag.entryAfter ["writeBoundary"] ''
    if [ ! -f "$HOME/.ssh/id_ed25519" ]; then
      run mkdir -p "$HOME/.ssh"
      run chmod 700 "$HOME/.ssh"
      run ${pkgs.openssh}/bin/ssh-keygen -t ed25519 -N "" -f "$HOME/.ssh/id_ed25519"
    fi
  '';

  programs.nixvim = {
    enable = true;

    # Reuse home-manager's pkgs (with allowUnfree) instead of nixvim's own instance
    nixpkgs.pkgs = pkgs;

    globals = {
      mapleader = " ";
    };

    opts = {
      expandtab = true;
      list = true;
      listchars = "tab:› ,space:·,leadmultispace:· ,trail:·,precedes:«,extends:»,eol:¬";
      relativenumber = true;
      shiftwidth = 2;
      mouse = "";
    };

    # Configure diagnostics
    diagnostic.settings = {
      virtual_text = {
        enable = true;
        spacing = 2;
        prefix = "●";
      };

      underline = true;
      update_in_insert = true;

      signs = {
        enable = true;
        config = {
          Error = {text = "✘";};
          Warn = {text = "▲";};
          Info = {text = "";};
          Hint = {text = "⚑";};
        };
      };
    };

    keymaps = [
      {mode = "n"; key = "gd"; action = "<cmd>lua vim.lsp.buf.definition()<CR>"; options.desc = "Go to definition";}
      {mode = "n"; key = "gr"; action = "<cmd>lua vim.lsp.buf.references()<CR>"; options.desc = "References";}
      {mode = "n"; key = "gi"; action = "<cmd>lua vim.lsp.buf.implementation()<CR>"; options.desc = "Go to implementation";}
      {mode = "n"; key = "K"; action = "<cmd>lua vim.lsp.buf.hover()<CR>"; options.desc = "Hover docs";}
      {mode = "n"; key = "<leader>rn"; action = "<cmd>lua vim.lsp.buf.rename()<CR>"; options.desc = "Rename symbol";}
      {mode = "n"; key = "<leader>ca"; action = "<cmd>lua vim.lsp.buf.code_action()<CR>"; options.desc = "Code action";}
      {mode = "n"; key = "<leader>e"; action = "<cmd>lua vim.diagnostic.open_float()<CR>"; options.desc = "Line diagnostics";}
      {mode = "n"; key = "[d"; action = "<cmd>lua vim.diagnostic.goto_prev()<CR>"; options.desc = "Previous diagnostic";}
      {mode = "n"; key = "]d"; action = "<cmd>lua vim.diagnostic.goto_next()<CR>"; options.desc = "Next diagnostic";}
      {mode = "n"; key = "<leader>fmt"; action = "<cmd>lua vim.lsp.buf.format()<CR>"; options.desc = "Format buffer";}
    ];

    # Colorscheme
    colorschemes.tokyonight = {
      enable = true;

      settings = {
        style = "night";
      };
    };

    # Plugins
    plugins = import ./nixvim/plugins.nix;

    # Extra plugins not managed by nixvim modules
    extraPlugins = [pkgs.vimPlugins.plenary-nvim];

    # Extra config
    extraConfigLua = ''
      vim.filetype.add({
        extension = {
          fmf = "yaml",
        },
      })
    '';
  };
}
