{ config, pkgs, ... }:

# Shufflecake is a plausible-deniability layer for *secondary* volumes, not a
# replacement for LUKS on root. Upstream calls it "still experimental
# software, please do not rely on its security for anything important", has
# had no independent security audit, and tests only on Debian/Ubuntu.
#
# So this makes the dm-sflc module and the CLI available to use on a spare
# disk or USB stick. Root stays on LUKS2 (see disko.nix).

let
  shufflecake = config.boot.kernelPackages.shufflecake;

  # The package splits into `out` (lib/modules/.../dm-sflc.ko) and `bin`, and
  # sets meta.outputsToInstall = [ "bin" ]. Passing the bare derivation to
  # extraModulePackages therefore symlinks the CLI into the module tree and
  # NOT the module -- modprobe then reports the module as missing. Ask for the
  # `out` output explicitly.
  moduleOut = shufflecake.out;

  # The CLI sits at $bin/shufflecake, not $bin/bin/shufflecake, so it never
  # lands on PATH from systemPackages. Link it into a proper bin/.
  cli = pkgs.runCommand "shufflecake-cli" { } ''
    mkdir -p $out/bin
    ln -s ${shufflecake.bin}/shufflecake $out/bin/shufflecake
  '';
in
{
  # Loadable via `modprobe dm-sflc`, not auto-loaded at boot.
  boot.extraModulePackages = [ moduleOut ];

  environment.systemPackages = [ cli ];
}
