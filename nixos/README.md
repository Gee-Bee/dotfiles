# NixOS

Declarative workstation configurations (`t530`, `t530i`). Disks are LUKS2-encrypted; secrets live in a separate private repo that `bootstrap` clones.

## Fresh install

Before you start: push both repos and back up data. The SSD gets erased. Bitwarden 2FA / email codes must be reachable from another device.

Boot the minimal ISO in legacy (BIOS) mode, then:

```bash
nmtui   # Wi-Fi only
nix-shell -p git --run 'git clone https://github.com/Gee-Bee/dotfiles'
sudo bash dotfiles/nixos/install.sh t530   # any directory name from nixos/hosts
reboot
```

If the internal disk is not `/dev/sda`, change `disk` in `install.sh` and set `boot.loader.grub.device` for that host.

First login as `gb`:

```bash
bootstrap
```

`bootstrap` configures Bitwarden EU, prompts for credentials, writes `~/.ssh/id_ed25519{,.pub}` from the `id_ed25519` vault item, switches the `dotfiles` `origin` remote to SSH (cloning `dotfiles` only if the directory does not exist yet), clones the private secrets repo (URL read from the item's notes), and runs `make links` in it.

Back up the LUKS header and commit the host files:

```bash
sudo cryptsetup luksHeaderBackup /dev/disk/by-label/cryptroot --header-backup-file ~/luks-header.img
sudo chown gb ~/luks-header.img   # move it to offline storage, then delete
cd ~/src/dotfiles && git add nixos/hosts && git commit -m "Reinstall with LUKS" && git push
```

## Rebuilding

```bash
nix-up    # sudo nixos-rebuild switch --flake ~/src/dotfiles/nixos
nix-test  # sudo nixos-rebuild test --flake ~/src/dotfiles/nixos
```
