# NixOS

Declarative workstation configurations (`t530`, `t530i`). Disks are LUKS2-encrypted; secrets live in a separate private repo that `bootstrap` clones.

## Fresh install

Before you start: push both repos and back up data. The SSD gets erased. Bitwarden 2FA / email codes must be reachable from another device. Boot the minimal ISO in legacy (BIOS) mode. Paste block by block, and never paste anything after a command that asks for a passphrase or password.

Prepare (the LUKS passphrase is typed on this layout, prefer ASCII):

```bash
sudo -i
loadkeys pl
nmtui   # Wi-Fi only
export NIX_CONFIG="experimental-features = nix-command flakes"
host=t530   # or t530i
lsblk -o NAME,SIZE,MODEL   # internal disk must be /dev/sda
```

If the internal disk is not `/dev/sda`: adjust the commands and set `boot.loader.grub.device` (by-id path) in the host config after cloning.

Partition and encrypt:

```bash
wipefs -a /dev/sda
blkdiscard -f /dev/sda   # destroys all data on the SSD
parted -s -a optimal /dev/sda -- mklabel gpt \
  mkpart bios 1MiB 2MiB set 1 bios_grub on \
  mkpart boot ext4 2MiB 1GiB \
  mkpart root 1GiB 100%
udevadm settle
cryptsetup luksFormat --type luks2 --sector-size 4096 --label cryptroot /dev/sda3
```

```bash
cryptsetup open /dev/sda3 cryptroot
```

The mapper name must stay `cryptroot`: `nixos-generate-config` uses it as the `boot.initrd.luks.devices` attribute name.

Install:

```bash
mkfs.ext4 -F -L boot /dev/sda2
mkfs.ext4 -F -L root /dev/mapper/cryptroot
mount /dev/mapper/cryptroot /mnt
mkdir /mnt/boot && mount /dev/sda2 /mnt/boot
udevadm settle
nixos-generate-config --root /mnt

repo=/mnt/home/gb/src/dotfiles
nix shell nixpkgs#git -c git clone https://github.com/Gee-Bee/dotfiles $repo
cp /mnt/etc/nixos/hardware-configuration.nix $repo/nixos/hosts/$host/
echo '{ boot.initrd.luks.devices.cryptroot.allowDiscards = true; }' > $repo/nixos/hosts/$host/luks.nix
nixos-install --no-root-passwd --option accept-flake-config true --flake "path:$repo/nixos#$host"
```

```bash
nixos-enter --root /mnt -c 'chown -R gb:users /home/gb && passwd gb'
```

```bash
reboot
```

First login as `gb`:

```bash
nmtui   # Wi-Fi only
bootstrap
```

`bootstrap` configures Bitwarden EU, prompts for credentials, writes `~/.ssh/id_ed25519{,.pub}` from the `id_ed25519` vault item, switches the `dotfiles` `origin` remote to SSH (cloning `dotfiles` only if the directory does not exist yet), clones the private secrets repo (URL read from the item's notes), and runs `make links` in it.

Back up the LUKS header and commit the host files:

```bash
sudo cryptsetup luksHeaderBackup /dev/sda3 --header-backup-file ~/luks-header.img
sudo chown gb ~/luks-header.img   # move it to offline storage, then delete
cd ~/src/dotfiles && git add nixos/hosts && git commit -m "Reinstall with LUKS" && git push
```

Troubleshooting: if the BIOS does not boot the disk, from the live ISO run `parted /dev/sda disk_set pmbr_boot on`.

## Rebuilding

```bash
nix-up    # sudo nixos-rebuild switch --flake ~/src/dotfiles/nixos
nix-test  # sudo nixos-rebuild test --flake ~/src/dotfiles/nixos
```
