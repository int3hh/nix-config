{ inputs, pkgs, ... }:

# nixvim without home-manager. Its wrappers/nixos.nix and wrappers/hm.nix both
# import the same _shared.nix, so `programs.nixvim` takes identical options
# either way -- the home-manager config below is a verbatim port.
#
# The input tracks the nixos-26.05 branch and follows our nixpkgs, so there is
# no second nixpkgs to download.
{
  imports = [ inputs.nixvim.nixosModules.nixvim ];

  programs.nixvim = {
    enable = true;

    # Reuse the system pkgs instead of nixvim's own nixpkgs instance.
    nixpkgs.pkgs = pkgs;

    globals.mapleader = " ";

    opts = {
      expandtab = true;
      list = true;
      listchars = "tab:› ,space:·,leadmultispace:· ,trail:·,precedes:«,extends:»,eol:¬";
      number = true;
      relativenumber = true;
      shiftwidth = 2;
      mouse = "";
    };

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
          Error = { text = "✘"; };
          Warn = { text = "▲"; };
          Info = { text = ""; };
          Hint = { text = "⚑"; };
        };
      };
    };

    keymaps = [
      { mode = "n"; key = "gd"; action = "<cmd>lua vim.lsp.buf.definition()<CR>"; options.desc = "Go to definition"; }
      { mode = "n"; key = "gr"; action = "<cmd>lua vim.lsp.buf.references()<CR>"; options.desc = "References"; }
      { mode = "n"; key = "gi"; action = "<cmd>lua vim.lsp.buf.implementation()<CR>"; options.desc = "Go to implementation"; }
      { mode = "n"; key = "K"; action = "<cmd>lua vim.lsp.buf.hover()<CR>"; options.desc = "Hover docs"; }
      { mode = "n"; key = "<leader>rn"; action = "<cmd>lua vim.lsp.buf.rename()<CR>"; options.desc = "Rename symbol"; }
      { mode = "n"; key = "<leader>ca"; action = "<cmd>lua vim.lsp.buf.code_action()<CR>"; options.desc = "Code action"; }
      { mode = "n"; key = "<leader>e"; action = "<cmd>lua vim.diagnostic.open_float()<CR>"; options.desc = "Line diagnostics"; }
      { mode = "n"; key = "[d"; action = "<cmd>lua vim.diagnostic.goto_prev()<CR>"; options.desc = "Previous diagnostic"; }
      { mode = "n"; key = "]d"; action = "<cmd>lua vim.diagnostic.goto_next()<CR>"; options.desc = "Next diagnostic"; }
      { mode = "n"; key = "<leader>fmt"; action = "<cmd>lua vim.lsp.buf.format()<CR>"; options.desc = "Format buffer"; }
    ];

    colorschemes.tokyonight = {
      enable = true;
      settings.style = "night";
    };

    plugins = import ./plugins.nix;

    extraPlugins = [ pkgs.vimPlugins.plenary-nvim ];

    extraConfigLua = ''
      vim.filetype.add({
        extension = {
          fmf = "yaml",
        },
      })
    '';
  };
}
