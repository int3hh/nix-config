#!/usr/bin/env bash
# Install this configuration onto a machine -- VM or real hardware.
#
# Reads the field manifest from templates.nix, prompts for each value, writes
# them to local.nix, partitions and encrypts the target disk with disko,
# generates hardware-configuration.nix for whatever it is running on, and
# installs.
#
# No file in the tree is rewritten. Everything machine-specific lands in
# local.nix and hardware-configuration.nix, both gitignored -- so the
# installed /etc/nixos stays a clean checkout of the upstream repo that you
# can edit, commit and push from directly.

set -euo pipefail

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="/tmp/nixos-install-build"
SECRET_DIR="/etc/nixos-secret"
FLAKE_ATTR="nixos"
NIX=(nix --extra-experimental-features nix-command --extra-experimental-features flakes)

bold()  { printf '\033[1m%s\033[0m\n' "$*"; }
info()  { printf '\033[36m==>\033[0m %s\n' "$*"; }
warn()  { printf '\033[33m warn\033[0m %s\n' "$*"; }
die()   { printf '\033[31merror\033[0m %s\n' "$*" >&2; exit 1; }

# ---------------------------------------------------------------- preflight --

[[ $EUID -eq 0 ]] || die "run as root (the disk gets repartitioned)"
command -v nix >/dev/null            || die "nix not found -- boot a NixOS installer ISO"
command -v nixos-install >/dev/null  || die "nixos-install not found -- not a NixOS installer?"

if [[ ! -d /sys/firmware/efi ]]; then
  cat >&2 <<'EOT'
error  /sys/firmware/efi is missing: this machine booted in legacy BIOS mode.

  This config is UEFI-only by design -- systemd-boot has no BIOS mode, and
  disko lays down an EF00 ESP with no ef02 BIOS-boot partition. Installing
  anyway would produce a system that cannot boot.

  In a VM, selecting UEFI in virt-manager only takes effect for a VM that has
  not been created yet -- changing firmware on an existing VM silently keeps
  the old setting. Delete the VM *and its disk*, then create a new one with
  "Customize configuration before install" -> Overview -> Firmware -> UEFI.

  Check what the host thinks the VM is:      virsh dumpxml <vm> | grep -i loader
  If there is no <loader> line, it is BIOS.
  If virt-manager offers no UEFI option, the host is missing OVMF:
      Fedora:  sudo dnf install edk2-ovmf && sudo systemctl restart libvirtd

EOT
  exit 1
fi

[[ -f "$SRC/templates.nix" ]] || die "templates.nix not found next to install.sh"
[[ -f "$SRC/flake.nix" ]]     || die "flake.nix not found next to install.sh"

# mkpasswd is not on every ISO; fall back to fetching it.
if command -v mkpasswd >/dev/null; then
  MKPASSWD=(mkpasswd)
else
  info "mkpasswd not present, will fetch it from nixpkgs"
  MKPASSWD=("${NIX[@]}" shell nixpkgs#mkpasswd -c mkpasswd)
fi

# ------------------------------------------------------------------ prompts --

declare -A ANSWER
declare -a ORDER

ask_one() {
  local key="$1" prompt="$2" default="$3" regex="$4" help="$5" value
  while true; do
    printf '\n  %s\n' "$help"
    # Read the terminal explicitly. Without this, any stdin redirection in a
    # caller silently feeds its data here instead of the user's keystrokes.
    if [[ -n "$default" ]]; then
      read -r -p "  ${prompt} [${default}]: " value < /dev/tty
      value="${value:-$default}"
    else
      read -r -p "  ${prompt}: " value < /dev/tty
    fi
    [[ -z "$value" ]] && { warn "required"; continue; }
    if [[ "$value" =~ $regex ]]; then
      ANSWER["$key"]="$value"
      ORDER+=("$key")
      return
    fi
    warn "does not match ${regex}"
  done
}

bold "NixOS installer"
info "reading fields from templates.nix"
TSV="$("${NIX[@]}" eval --raw -f "$SRC/templates.nix" tsv)" || die "could not evaluate templates.nix"

echo
lsblk -dpno NAME,SIZE,MODEL || true

# Collect the lines first rather than looping with stdin redirected, so the
# prompts inside ask_one cannot read from the manifest.
mapfile -t TSV_LINES <<< "$TSV"
for line in "${TSV_LINES[@]}"; do
  [[ -z "$line" ]] && continue
  # \x1f, not tab: see the note in templates.nix. A tab would collapse the
  # empty `default` fields and shift every later value.
  IFS=$'\x1f' read -r key prompt default regex help <<< "$line"
  ask_one "$key" "$prompt" "$default" "$regex" "$help"
done

DISK="/dev/${ANSWER[disk]}"
[[ -b "$DISK" ]] || die "$DISK is not a block device"

# Refuse to eat the disk we are running from.
if findmnt -no SOURCE / | grep -q "$(basename "$(readlink -f "$DISK")")"; then
  die "$DISK appears to hold the running system"
fi

# ----------------------------------------------------------------- password --

echo
while true; do
  read -r -s -p "  Password for ${ANSWER[username]}: " PW1 < /dev/tty; echo
  read -r -s -p "  Again: " PW2 < /dev/tty; echo
  [[ -n "$PW1" ]] || { warn "empty"; continue; }
  [[ "$PW1" == "$PW2" ]] && break
  warn "passwords differ"
done
PWHASH="$(printf '%s' "$PW1" | "${MKPASSWD[@]}" -m yescrypt -s)"
unset PW1 PW2
[[ -n "$PWHASH" ]] || die "mkpasswd produced nothing"

# ------------------------------------------------------------------ confirm --

echo
bold "About to install"
for key in "${ORDER[@]}"; do
  printf '  %-12s %s\n' "$key" "${ANSWER[$key]}"
done
echo
warn "$DISK will be repartitioned and every byte on it destroyed."
read -r -p "  Type the disk name to confirm ($(basename "$DISK")): " CONFIRM < /dev/tty
[[ "$CONFIRM" == "$(basename "$DISK")" ]] || die "aborted"

# ------------------------------------------------------------------- prepare --

info "preparing configuration in $WORK"
rm -rf "$WORK"
cp -a "$SRC" "$WORK"

# Flakes only see files git knows about, and both local.nix and
# hardware-configuration.nix are gitignored. Staging is enough -- no commit,
# so neither can end up in a push by accident.
stage() {
  [[ -d "$WORK/.git" ]] || return 0
  git -C "$WORK" add -f -- "$@" 2>/dev/null || true
}

info "writing local.nix"
{
  echo "# Written by install.sh. Edit freely; nothing regenerates it."
  echo "{"
  for key in "${ORDER[@]}"; do
    printf '  %s = "%s";\n' "$key" "${ANSWER[$key]}"
  done
  echo "}"
} > "$WORK/local.nix"
stage local.nix

# Prove the tree evaluates with these values before touching the disk.
info "checking the configuration evaluates"
"${NIX[@]}" eval --raw "$WORK#nixosConfigurations.${FLAKE_ATTR}.config.networking.hostName" >/dev/null \
  || die "configuration does not evaluate with the values given"

# --------------------------------------------------------------------- disko --

info "partitioning and encrypting $DISK with disko"
warn "you will be asked for a LUKS passphrase -- this is NOT the login password"
warn "you type it twice; if the two differ disko gives up and you rerun this"

# Two things about that prompt, both of which end the install silently
# otherwise. disko reads the passphrase from *stdin*, not /dev/tty, so it gets
# whatever stdin this script was handed -- pipe the script into bash and both
# reads hit EOF instantly, taking an empty passphrase. And on a mismatch
# disko's own script calls `exit 1` with no message, which set -e then turns
# into a wordless exit here. /dev/tty fixes the first, `|| die` explains the
# second.
"${NIX[@]}" run "$WORK#disko" -- --mode disko --flake "$WORK#${FLAKE_ATTR}" < /dev/tty \
  || die "disko failed -- if the two passphrases did not match, just rerun this script"

mountpoint -q /mnt || die "disko finished but /mnt is not mounted"

# ------------------------------------------------------------------- secrets --

info "writing password hash to ${SECRET_DIR}/password.hash"
install -d -m 0700 "/mnt${SECRET_DIR}"
printf '%s\n' "$PWHASH" > "/mnt${SECRET_DIR}/password.hash"
chmod 0400 "/mnt${SECRET_DIR}/password.hash"
unset PWHASH

# ------------------------------------------------------------------ hardware --

info "generating hardware-configuration.nix for this machine"
# --no-filesystems: disko owns fileSystems, the generator must not fight it.
nixos-generate-config --no-filesystems --root /mnt
cp /mnt/etc/nixos/hardware-configuration.nix "$WORK/hardware-configuration.nix"
stage hardware-configuration.nix

# The generator also drops a stock configuration.nix in there. Nothing reads
# /etc/nixos once the flake lives in the user's home, and leaving a second,
# stale configuration.nix on the disk is exactly the confusion the epilogue
# below promises does not exist.
rm -rf /mnt/etc/nixos

# hardware.nix sets these explicitly, so a generator that omits them is fine.
grep -q updateMicrocode "$WORK/hardware-configuration.nix" \
  || info "generator emitted no updateMicrocode -- hardware.nix sets Intel microcode anyway"
grep -q enableRedistributableFirmware "$WORK/hardware-configuration.nix" \
  || info "generator emitted no firmware line -- hardware.nix enables it anyway"

# ------------------------------------------------------------------- install --

# In the user's home, not /etc/nixos. /etc/nixos is root-owned, so every edit
# needs sudo and `git commit` there runs as root -- which fails outright,
# because cli.nix turns on commit signing system-wide and the signing key only
# exists in your home. Owning the repo yourself is also what the rest of the
# NixOS world does with flakes; /etc/nixos is the pre-flakes location.
#
# 1000:100 rather than names: the target's /etc/passwd does not exist yet from
# in here. user.nix pins uid 1000 and the default group is users (gid 100).
HOME_DIR="/mnt/home/${ANSWER[username]}"
REPO_DIR="$HOME_DIR/nix-config"

info "copying configuration to ${REPO_DIR#/mnt}"
install -d -m 0700 -o 1000 -g 100 "$HOME_DIR"
rm -rf "$REPO_DIR"
install -d -m 0755 "$REPO_DIR"
cp -a "$WORK/." "$REPO_DIR/"
chown -R 1000:100 "$HOME_DIR"

info "running nixos-install (this takes a while)"
nixos-install --flake "${REPO_DIR}#${FLAKE_ATTR}" --no-root-password

echo
bold "Done."
cat <<EOF

  Your configuration lives at ~/nix-config, owned by ${ANSWER[username]}.
  There is no /etc/nixos, so always pass --flake.

  Install a package
    edit ~/nix-config/modules/dev-packages.nix, add it to the list, then
      sudo nixos-rebuild switch --flake ~/nix-config#${FLAKE_ATTR}
    Try one first without installing:  nix shell nixpkgs#cowsay

  Update everything
    cd ~/nix-config
    nix flake update                # bumps nixpkgs and the other inputs
    sudo nixos-rebuild switch --flake ~/nix-config#${FLAKE_ATTR}
    Roll back if it breaks:  sudo nixos-rebuild switch --rollback
    Older builds also stay in the boot menu.

  If it is a git repo
    New files are invisible to a flake until \`git add\`ed -- a module you
    create and forget to add will look like it does nothing.
    local.nix and hardware-configuration.nix are gitignored and force-staged
    so the flake can see them; commit by naming paths explicitly
    (git commit -- modules/dev-packages.nix) or they ride along into a push.

  After first login
    1. An SSH key is generated for git signing.
       Add ~/.ssh/id_ed25519.pub to your forge.
    2. Flatpaks install on a timer 3 minutes after boot:
       systemctl status flatpak-provision
    3. The VPN killswitch is inert until vpnServers is filled in
       in modules/killswitch.nix. Until then there is no killswitch.

EOF
