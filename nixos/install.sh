#!/usr/bin/env bash
# Fresh install from the minimal NixOS ISO. Erases /dev/sda.
# Usage: sudo bash dotfiles/nixos/install.sh <host>
set -euo pipefail

die() { echo "error: $*" >&2; exit 1; }

host=${1:-}
nixos_dir=$(cd "$(dirname "$0")" && pwd)
mapfile -t hosts < <(find "$nixos_dir/hosts" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort)
disk=/dev/sda   # must match boot.loader.grub.device
repo=/mnt/home/gb/src/dotfiles
export NIX_CONFIG="experimental-features = nix-command flakes"

[[ " ${hosts[*]} " == *" $host "* ]] || die "usage: $0 <host>, available: ${hosts[*]}"
[[ $EUID -eq 0 ]] || die "run as root"
[[ ! -d /sys/firmware/efi ]] || die "boot the ISO in legacy (BIOS) mode"
[[ -b $disk ]] || die "$disk not found"
[[ $(lsblk -dno TRAN "$disk") != usb ]] || die "$disk is a USB device"

lsblk -o NAME,SIZE,MODEL,TRAN
read -rp "ALL DATA on $disk will be destroyed. Type ERASE to continue: " answer
[[ $answer == ERASE ]] || die "aborted"

loadkeys pl || true   # the passphrase is typed on this layout

# Clean up after a previous, interrupted run
umount -R /mnt 2>/dev/null || true
cryptsetup close cryptroot 2>/dev/null || true

wipefs -a "$disk"
blkdiscard -f "$disk" || echo "warning: discard failed, old data may remain"
parted -s -a optimal "$disk" -- mklabel gpt \
  mkpart bios 1MiB 2MiB set 1 bios_grub on \
  mkpart boot ext4 2MiB 1GiB \
  mkpart root 1GiB 100%
parted -s "$disk" disk_set pmbr_boot on   # some BIOSes refuse to boot GPT without it
udevadm settle

echo "Set the LUKS passphrase (prefer ASCII):"
cryptsetup luksFormat -q -y --type luks2 --sector-size 4096 --label cryptroot "${disk}3"
echo "Unlock the new volume:"
# The name "cryptroot" is used by nixos-generate-config and luks.nix
cryptsetup open "${disk}3" cryptroot

mkfs.ext4 -F -L boot "${disk}2"
mkfs.ext4 -F -L root /dev/mapper/cryptroot
mount /dev/mapper/cryptroot /mnt
mkdir /mnt/boot
mount "${disk}2" /mnt/boot
udevadm settle
nixos-generate-config --root /mnt

mkdir -p "$repo"
cp -a "$nixos_dir/../." "$repo"
cp /mnt/etc/nixos/hardware-configuration.nix "$repo/nixos/hosts/$host/"
echo '{ boot.initrd.luks.devices.cryptroot.allowDiscards = true; }' > "$repo/nixos/hosts/$host/luks.nix"
nixos-install --no-root-passwd --option accept-flake-config true --flake "path:$repo/nixos#$host"

# Carry the live ISO's Wi-Fi profiles over, so first login is already online
mkdir -p /mnt/etc/NetworkManager
cp -a /etc/NetworkManager/system-connections /mnt/etc/NetworkManager/ 2>/dev/null || true

nixos-enter --root /mnt -c 'chown -R gb:users /home/gb && chmod 700 /home/gb'
echo "Set the password for gb:"
until nixos-enter --root /mnt -c 'passwd gb'; do :; done

echo "Done. Run: reboot"
