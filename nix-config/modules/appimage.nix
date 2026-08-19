{ pkgs, ... }:

let
  # The one folder an AppImage may see. Everything else under /home is
  # replaced by an empty tmpfs, so this is also where AppImages must LIVE:
  # one sitting in ~/Downloads is invisible inside the sandbox and will not
  # launch. Move it here first.
  jail = "AppImages";

  # appimage-run is a buildFHSEnv, which is itself a bwrap sandbox -- but a
  # permissive one. build-fhsenv-bubblewrap loops over every top-level
  # directory and bind-mounts it READ-WRITE:
  #
  #   for dir in /*; do
  #     if [[ -d "$dir" ]] && [[ -z "${ignored_set[$dir]:-}" ]]; then
  #       auto_mounts+=(--bind "$dir" "$dir")
  #     fi
  #   done
  #
  # so an AppImage gets the whole of /home -- documents, ~/.ssh, browser
  # profiles, the KeePassXC database -- with write access.
  #
  # extraBwrapArgs is concatenated LAST into the bwrap command line, and
  # bwrap applies mount operations in order, so a later --tmpfs wins over
  # the earlier --bind. That ordering is the entire mechanism here.
  #
  # Shape: $HOME itself is a throwaway tmpfs and the jail folder stays at
  # its REAL path. Mounting the folder as $HOME instead was tried and does
  # not work -- the folder's own path stops existing inside the sandbox, so
  # bwrap dies with "Can't chdir to /home/<user>/AppImages" the moment you
  # launch an AppImage from the folder it lives in. Keeping real paths
  # costs a tmpfs $HOME, hence the two dotfile binds below so settings
  # survive a restart.
  confine = [
    "--tmpfs /home"
    # $HOME no longer exists after that tmpfs; recreate it empty so an app
    # that only wants somewhere to scribble still starts.
    ''--dir "$HOME"''
    ''--bind-try "$HOME/${jail}" "$HOME/${jail}"''
    # Persist app settings into the jail rather than losing them with the
    # tmpfs. --bind-try, not --bind: a missing directory must not abort the
    # launch, it just means nothing persists until tmpfiles creates it.
    ''--bind-try "$HOME/${jail}/.config" "$HOME/.config"''
    ''--bind-try "$HOME/${jail}/.local" "$HOME/.local"''
    # Land in the jail rather than wherever the shell happened to be.
    # buildFHSEnv otherwise emits --chdir "$(pwd)", and any cwd under /home
    # that is not the jail no longer exists inside the sandbox -- so
    # launching from, say, a project directory died with
    #   bwrap: Can't chdir to /home/<user>/whatever
    # Landing here keeps BOTH `./Foo.AppImage` from inside the folder and an
    # absolute path from anywhere else working. chdirToPwd below drops the
    # original --chdir; two of them do work (last wins) but bwrap then warns
    # on every single launch.
    ''--chdir "$HOME/${jail}"''
  ];

  # appimage-run exposes only `extraPkgs` through .override, so reach the
  # bwrap arguments by substituting buildFHSEnv itself -- it is a function
  # argument, so override replaces it with this wrapper.
  confinedAppimageRun = pkgs.appimage-run.override {
    buildFHSEnv =
      args:
      pkgs.buildFHSEnv (
        args
        // {
          chdirToPwd = false;
          extraBwrapArgs = (args.extraBwrapArgs or [ ]) ++ confine;
        }
      );
  };
in
{
  # Run .AppImage files directly: `./Foo.AppImage`, or from Files.
  #
  # An AppImage is an ELF stub wrapping a squashfs payload that expects an
  # FHS tree -- /usr/lib, /lib64, an interpreter at /lib64/ld-linux-*.so --
  # none of which NixOS has, so running one unaided fails immediately.
  # appimage-run mounts the payload and executes it inside a buildFHSEnv
  # that supplies those paths.
  #
  # `binfmt` registers the AppImage magic bytes with the kernel so the
  # loader routes such a file to appimage-run instead of failing. Upstream
  # registers BOTH type 1 (\x7fELF....AI\x01) and type 2 (...AI\x02); a
  # hand-rolled boot.binfmt.registrations block that covers only type 2 --
  # the version usually copied around -- silently leaves older images
  # broken. Reason enough to use the module rather than open-code it.
  #
  # Because binfmt invokes `package`, the confinement above applies to a
  # double-click in Files exactly as it does to a shell invocation. There
  # is no unconfined path left in.
  #
  # NOT a hard security boundary. /run stays bound, so the Wayland socket,
  # the session D-Bus and PipeWire remain reachable, and bwrap is invoked
  # with --dev-bind /dev /dev. A deliberately malicious AppImage can still
  # talk to the session bus. What this does stop is an otherwise legitimate
  # app reading or trashing $HOME. For genuinely untrusted binaries use a
  # flatpak (flatpak.nix) or a Lima VM (virtualisation.nix) instead.
  #
  # If an image dies on a missing library, widen the runner rather than
  # installing the library system-wide -- note this composes with the
  # override above, so keep the buildFHSEnv wrapper if you add extraPkgs:
  #
  #   programs.appimage.package = pkgs.appimage-run.override {
  #     extraPkgs = pkgs: [ pkgs.ffmpeg ];
  #     buildFHSEnv = ...;   # as in `confinedAppimageRun`
  #   };
  programs.appimage = {
    enable = true;
    binfmt = true;
    package = confinedAppimageRun;
  };

  # The jail must exist before the first launch, otherwise --bind-try skips
  # it and the app opens onto a bare tmpfs with nowhere to persist. 0700:
  # this holds application state, and nothing else on a single-user machine
  # has any business reading it.
  systemd.user.tmpfiles.rules = [
    "d %h/${jail} 0700 - - -"
    "d %h/${jail}/.config 0700 - - -"
    "d %h/${jail}/.local 0700 - - -"
  ];
}
