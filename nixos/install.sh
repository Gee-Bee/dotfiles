#!/usr/bin/env bash
# Fresh install from the minimal NixOS ISO. Erases the host's configured disk.
# Usage: sudo bash dotfiles/nixos/install.sh <host>
set -euo pipefail

die() { echo "error: $*" >&2; exit 1; }

host=${1:-}
nixos_dir=$(cd "$(dirname "$0")" && pwd)
mapfile -t hosts < <(find "$nixos_dir/hosts" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort)
repo=/mnt/home/gb/src/dotfiles
export NIX_CONFIG="experimental-features = nix-command flakes"

[[ " ${hosts[*]} " == *" $host "* ]] || die "usage: $0 <host>, available: ${hosts[*]}"
disk=$(nix eval --raw "path:$nixos_dir#nixosConfigurations.$host.config.disko.devices.disk.main.device") || die "cannot evaluate disk for $host"
[[ $EUID -eq 0 ]] || die "run as root"
[[ -d /sys/firmware/efi ]] || die "boot the ISO in UEFI mode"
[[ -b $disk ]] || die "$disk not found"
[[ $(lsblk -dno TRAN "$disk") != usb ]] || die "$disk is a USB device"

lsblk -o NAME,SIZE,MODEL,TRAN
read -rp "ALL DATA on $disk will be destroyed. Type ERASE to continue: " answer
[[ $answer == ERASE ]] || die "aborted"

loadkeys pl || true   # the passphrase is typed on this layout

# Clean up after a previous, interrupted run
umount -R /mnt 2>/dev/null || true
cryptsetup close cryptroot 2>/dev/null || true

blkdiscard -f "$disk" || echo "warning: discard failed, old data may remain"
nix run github:nix-community/disko/latest -- --mode destroy,format,mount --yes-wipe-all-disks --flake "path:$nixos_dir#$host"

mkdir -p "$repo"
cp -a "$nixos_dir/../." "$repo"
# The committed hardware-configuration.nix is the source of truth.
hw="$repo/nixos/hosts/$host/hardware-configuration.nix"
[[ -e $hw ]] || nixos-generate-config --no-filesystems --show-hardware-config > "$hw"
nixos-install --no-root-passwd --option accept-flake-config true --flake "path:$repo/nixos#$host"

# Carry the live ISO's Wi-Fi profiles over, so first login is already online
mkdir -p /mnt/etc/NetworkManager
cp -a /etc/NetworkManager/system-connections /mnt/etc/NetworkManager/ 2>/dev/null || true

nixos-enter --root /mnt -c 'chown -R gb:users /home/gb && chmod 700 /home/gb'
echo "Set the password for gb:"
until nixos-enter --root /mnt -c 'passwd gb'; do :; done

echo "Done. Run: reboot"
