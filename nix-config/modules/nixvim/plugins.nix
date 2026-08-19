{
  lualine.enable = true;

  which-key.enable = true;

  cmp = {
    enable = true;
  };

  cmp-buffer.enable = true;
  cmp-nvim-lsp.enable = true;
  cmp-nvim-lua.enable = true;
  cmp-path.enable = true;
  luasnip.enable = true;
  cmp_luasnip.enable = true;

  efmls-configs = {
    enable = true;

    # Renamed from `setup` upstream.
    languages = {
      bash = {
        formatter = "shfmt";
      };

      go = {
        formatter = "gofmt";
        linter = "go_revive";
      };

      nix = {
        formatter = "alejandra";
      };

      python = {
        formatter = "ruff";
        linter = "ruff";
      };

      rust = {
        formatter = "rustfmt";
      };

      yaml = {
        formatter = "prettier";
      };

      html = {
        formatter = "prettier";
      };
    };
  };

  lsp = {
    enable = true;

    servers = {
      ansiblels = {
        package = null;
        enable = true;
      };

      bashls = {
        enable = true;
      };

      clangd = {
        enable = true;
      };

      html = {
        enable = true;
      };

      phpantom_lsp = {
        enable = true;
      };

      jinja_lsp = {
        package = null;
        enable = true;
      };

      nixd = {
        enable = true;
      };

      pyright = {
        enable = true;
      };

      rust_analyzer = {
        enable = true;
        installCargo = true;
        installRustc = true;
      };

      yamlls = {
        enable = true;
      };

      zls = {
        enable = true;
      };
    };
  };

  gitsigns.enable = true;

  lspsaga.enable = true;

  mini = {
    enable = true;

    mockDevIcons = true;

    modules = {
      icons = {
        enable = true;
      };
    };
  };

  telescope = {
    enable = true;

    keymaps = {
      "<leader>ff" = {action = "find_files"; options.desc = "Find files";};
      "<leader>fg" = {action = "live_grep"; options.desc = "Live grep";};
      "<leader>fb" = {action = "buffers"; options.desc = "Buffers";};
      "<leader>fh" = {action = "help_tags"; options.desc = "Help tags";};
      "<leader>fd" = {action = "diagnostics"; options.desc = "Diagnostics";};
      "<leader>fr" = {action = "oldfiles"; options.desc = "Recent files";};
      "<leader>fs" = {action = "lsp_document_symbols"; options.desc = "Document symbols";};
    };
  };

  treesitter = {
    enable = true;

    settings = {
      auto_install = true;
      ensure_installed = [
        "git_config"
        "git_rebase"
        "gitattributes"
        "gitcommit"
        "gitignore"
        "just"
        "make"
        "python"
      ];
    };
  };
}
