{ lib, pkgs, ... }:

# VSCodium rather than VS Code: same editor, MIT build, no Microsoft telemetry
# and no Microsoft-branded marketplace. Its extension gallery is Open VSX.
#
# Extensions are baked into the derivation. vscode-with-extensions wraps the
# binary with `--extensions-dir <store path>`, so the extension directory is
# READ-ONLY: installing from the Extensions pane will fail. That is the trade
# for having the editor's plugin set survive a reinstall -- add extensions to
# the list below and rebuild.

let
  # For extensions nixpkgs does not carry. Open VSX rather than the Microsoft
  # marketplace because that is the gallery VSCodium actually ships (its
  # product.json serviceUrl points at open-vsx.org), so this matches what the
  # editor would install by hand.
  #
  # Nothing here auto-updates: a bump is a version + hash edit. Get the hash
  # with `nix store prefetch-file <url>`, and cross-check it against the
  # `.sha256` file Open VSX publishes next to every vsix.
  fromOpenVsx =
    {
      publisher,
      name,
      version,
      hash,
      license,
    }:
    pkgs.vscode-utils.buildVscodeMarketplaceExtension {
      mktplcRef = { inherit publisher name version; };
      vsix = pkgs.fetchurl {
        url = "https://open-vsx.org/api/${publisher}/${name}/${version}/file/${publisher}.${name}-${version}.vsix";
        inherit hash;
      };
      meta = { inherit license; };
    };

  # The community remote-SSH for VSCodium. Not in nixpkgs, and not on the
  # Microsoft marketplace at all -- unlike ms-vscode-remote.remote-ssh it is
  # built for non-Microsoft builds and is MIT, so no unfree.nix entry.
  #
  # It declares the `resolvers` and `contribViewsRemote` proposed APIs, and
  # VSCodium's product.json allowlists it for both (verified against this
  # nixpkgs' vscodium), so it loads rather than being silently inert.
  open-remote-ssh = fromOpenVsx {
    publisher = "jeanp413";
    name = "open-remote-ssh";
    version = "0.3.1";
    # Matches the sha256 Open VSX publishes for this exact file.
    hash = "sha256-xvFrIlq4aSXyvZ6Mxbox5hSXjM+hIPFQm99umeW+8T8=";
    license = lib.licenses.mit;
  };

  open-dev-container = pkgs.callPackage "${pkgs.fetchFromGitHub {
    owner = "int3hh";
    repo = "open-dev-container";
    rev = "674405dc97d375366626f3b2b58dbd93ab6c713c";
    hash = "sha256-pxyoLgo3Hc4aUSqc72Y1IZLueEUCq4sGlNOgk3lYVXU=";
  }}/nix/package.nix" { };

  codium = pkgs.vscode-with-extensions.override {
    vscode = pkgs.vscodium;

    vscodeExtensions = with pkgs.vscode-extensions; [
      catppuccin.catppuccin-vsc

      # mkhl.direnv was here. programs.direnv in cli.nix still applies .envrc
      # to shells, so a terminal inside the editor gets the project toolchain;
      # what is gone is the editor process itself picking it up, so language
      # servers and tasks launched from the UI see the plain session PATH.

      # ms-vscode-remote.remote-containers was here. It cannot work on a
      # non-Microsoft build: its activate() registers one command, then hits
      #   if (!DevContainersOnlyLicensedForMicrosoftVSCode()) { log(...); return; }
      # and every real command -- attachToRunningContainer included -- is never
      # registered, so the palette reports "command not found". Confirmed
      # against this exact build; the message lands in its output channel.
      # Not a packaging problem: VSCodium does allowlist it for all seven
      # proposed APIs it declares, and it does load. It just refuses to run.
    ]
    ++ [
      # On connect it copies a server onto the remote host and runs it there.
      # It takes that from VSCodium's own serverDownloadUrlTemplate -- a
      # generic glibc tarball. That means:
      #  * the remote host needs an FHS dynamic loader. A NixOS remote (this
      #    config's own microVMs included) has none, so the server will not
      #    start until that host sets programs.nix-ld.enable = true.
      #  * first connect fetches from github.com, and the download is not in
      #    the nix store.
      open-remote-ssh

      # The replacement for remote-containers above: picks a running container,
      # drops an sshd + key into it, writes a managed Host block to
      # ~/.ssh/config and opens vscode-remote://ssh-remote+... -- which is
      # exactly what open-remote-ssh handles, so no Microsoft licence check.
      #
      # It shells out to `docker` by default. This host runs podman only, so
      # either set `openDevContainer.dockerPath` to "podman" in the editor's
      # settings.json, or turn on virtualisation.podman.dockerCompat.
      open-dev-container
    ];
  };
in
{
  # Only the wrapper, never pkgs.vscodium alongside it -- both install
  # bin/codium, and the shipped .desktop file has a bare `Exec=codium` that
  # resolves through PATH. Installing both makes which one launches an
  # ordering accident.
  environment.systemPackages = [ codium ];

  # The vscodium-settings user service lived here. It merged
  # dev.containers.dockerPath/dockerComposePath into settings.json, and those
  # were the only keys this config owned -- both existed solely for the
  # extension removed above. With it gone the service had nothing to merge,
  # so it went too rather than rewriting settings.json at every login for an
  # empty object. Restore it from git if this config ever owns a key again.
}
