# nix-config

NixOS flake for a GNOME laptop. One machine identity at a time — values live
in `local.nix` (gitignored, written by `install.sh`), everything else is
declarative in `modules/`.

- Install: `sudo ./install.sh` (from a NixOS installer ISO, UEFI only)
- Config lives at `~/nix-config` after install; there is no `/etc/nixos`

## No Secure Boot

Deliberate. Root is LUKS2, the boot menu editor is disabled, and that is
where it stops: Secure Boot via lanzaboote was tried and dropped as more
upkeep (key enrolment, firmware setup mode, re-signing, TPM re-enrolment
after every dbx update) than it buys on a laptop that is kept in hand.
Leave Secure Boot **off** in firmware or the unsigned systemd-boot will not
start. Do set a UEFI administrator password so nobody flips it on -- or off
-- behind your back.

## Updating

```
cd ~/nix-config
nix flake update                              # bump nixpkgs + other inputs
sudo nixos-rebuild switch --flake ~/nix-config#nixos
```

- Rollback: `sudo nixos-rebuild switch --rollback`, or pick an older
  generation in the boot menu.
- Flatpaks are **not** covered by the above: `flatpak update`
- Firmware (UEFI/SSD): `fwupdmgr refresh && fwupdmgr update`

## Cleaning up old generations

`modules/hardening.nix` already garbage-collects anything older than 14 days on
a timer. To do it by hand:

```
sudo nix-collect-garbage --delete-older-than 14d   # keep the last 2 weeks
sudo nix-collect-garbage -d                        # keep only the current one
nix-collect-garbage -d                             # same, for your user profile
sudo nixos-rebuild boot --flake ~/nix-config#nixos # drop the dead boot entries
```

- List first: `sudo nix-env -p /nix/var/nix/profiles/system --list-generations`
- Delete specific ones: `sudo nix-env -p /nix/var/nix/profiles/system --delete-generations 12 13`
- The last line is not optional — GC removes the generations, but the boot menu
  keeps advertising them until a rebuild regenerates the entries.
- `-d` leaves you nothing to roll back to. Reboot and confirm the current
  generation is good before running it.

## Adding a package

Add the name to the list in `modules/dev-packages.nix`, then rebuild:

```nix
environment.systemPackages = with pkgs; [
  cowsay
];
```

```
sudo nixos-rebuild switch --flake ~/nix-config#nixos
```

- Host-only (needs a display or USB) goes in `modules/cli.nix` instead.
- Try it first, no install: `nix run nixpkgs#cowsay`
- `nix-env -i` does not stick; it is undone by the next rebuild.

## Gotchas

- **Flakes only see files git knows.** A new module you forget to `git add`
  silently does nothing. `local.nix` and `hardware-configuration.nix` are
  gitignored and must stay *staged* (`git add -f ...`); commit by naming
  paths explicitly so they don't ride into a push.
- **VPN killswitch is inert** until `vpnServers` in `modules/killswitch.nix`
  is filled in. Until then there is no killswitch.
- **VSCodium extensions** are baked in — add to the list in
  `modules/vscodium.nix` and rebuild; the Extensions pane can't install.
- Secrets never go in the repo: the login hash lives in `/etc/nixos-secret/`.

## Layout

```
flake.nix            inputs (nixpkgs-26.05, disko, nixvim, ...)
configuration.nix    module list + boot basics
modules/             one file per concern; comments explain the why
local.nix            per-machine values (gitignored; see local.nix.example)
install.sh           guided install: prompts, disko, nixos-install
templates.nix        the fields install.sh asks for
```
