# The per-machine values install.sh asks for, and what to validate them
# against. install.sh turns the answers into local.nix; nothing in the tree is
# rewritten, so the checkout stays shareable and `git pull` never conflicts.
#
# `tsv` is built from builtins only (no nixpkgs), so the installer can read it
# with plain `nix eval --raw -f templates.nix tsv` and no jq or python.

let
  fields = [
    {
      key = "hostname";
      prompt = "Hostname";
      default = "nixos";
      # networking.hostName is strMatching; keep in sync or the build fails.
      regex = "^[a-zA-Z0-9]([a-zA-Z0-9_-]{0,61}[a-zA-Z0-9])?$";
      help = "DNS label. Letters, digits, dash, underscore.";
    }
    {
      key = "username";
      prompt = "Username";
      default = "";
      regex = "^[a-z_][a-z0-9_-]*$";
      help = "Login name. Also becomes /home/<name>.";
    }
    {
      key = "fullName";
      prompt = "Full name";
      default = "";
      # GECOS field: a colon would corrupt /etc/passwd.
      regex = "^[^:]+$";
      help = "Shown in GNOME. Anything except a colon.";
    }
    {
      key = "gitName";
      prompt = "Git author name";
      default = "";
      regex = "^[^:]+$";
      help = "user.name in /etc/gitconfig.";
    }
    {
      key = "gitEmail";
      prompt = "Git author email";
      default = "";
      regex = "^[^:@[:space:]]+@[^:@[:space:]]+\\.[^:@[:space:]]+$";
      help = "user.email in /etc/gitconfig.";
    }
    {
      key = "disk";
      prompt = "Target disk, path under /dev/";
      default = "";
      regex = "^[a-zA-Z0-9][a-zA-Z0-9/._-]*$";
      help = "e.g. nvme0n1, vda, sda, or disk/by-id/nvme-... (stable, preferred)";
    }
  ];

  # ASCII Unit Separator, not tab. Tab is an IFS *whitespace* character, so
  # bash `read` collapses runs of them -- any row with an empty `default`
  # would silently shift every later field left by one. \x1f is non-whitespace
  # and cannot occur in a prompt, regex or help string.
  sep = builtins.fromJSON "\"\\u001f\"";

  toLine =
    f:
    builtins.concatStringsSep sep [
      f.key
      f.prompt
      f.default
      f.regex
      f.help
    ];
in
{
  inherit fields;

  tsv = builtins.concatStringsSep "\n" (map toLine fields);
}
