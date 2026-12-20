# NixOS

Declarative workstation configurations (`t530`, `t530i`). Disks are LUKS2-encrypted; secrets live in a separate private repo that `bootstrap` clones.

## Fresh install

Before you start: push both repos and back up data. The SSD gets erased. Bitwarden 2FA / email codes must be reachable from another device.

Boot the minimal ISO in UEFI mode, then:

```bash
nmtui   # Wi-Fi only
nix-shell -p git --run 'git clone https://github.com/Gee-Bee/dotfiles'
sudo bash dotfiles/nixos/install.sh t530   # any directory name from nixos/hosts
reboot
```

`install.sh` partitions and formats the disk declaratively via disko (`hosts/disko.nix`). There are no UUIDs in the repo, so a reinstall leaves `git status` clean and nothing needs committing unless `git status` shows changes under `nixos/hosts`.

- Attach disks of other hosts, or an old disk of the same host, only after boot (duplicate partition labels).
- A disk that is not `/dev/sda` needs an override of `disko.devices.disk.main.device` in that host's `default.nix`.

First login as `gb`:

```bash
bootstrap
```

`bootstrap` configures Bitwarden EU, prompts for credentials, writes `~/.ssh/id_ed25519{,.pub}` from the `id_ed25519` vault item, switches the `dotfiles` `origin` remote to SSH (cloning `dotfiles` only if the directory does not exist yet), clones the private secrets repo (URL read from the item's notes), and runs `make links` in it.

Back up the LUKS header:

```bash
sudo cryptsetup luksHeaderBackup /dev/disk/by-label/cryptroot --header-backup-file ~/luks-header.img
sudo chown gb ~/luks-header.img   # move it to offline storage, then delete
```

## Rebuilding

```bash
nix-up    # sudo nixos-rebuild switch --flake ~/src/dotfiles/nixos
nix-test  # sudo nixos-rebuild test --flake ~/src/dotfiles/nixos
```

## Nixpkgs revisions and caches

`llm-agents`, `luciole`, and `umbriel` keep their own `nixpkgs` inputs because `cache.numtide.com` and `noctalia.cachix.org` are keyed on those revisions. Add a `nixpkgs.follows` on a cached flake only if an empty-store dry-run shows no heavy (Qt, Rust, C++, kernel) builds. After `nix flake update`, re-run `./scripts/closure-report.sh`; duplicated GiB usually means two different `glibc` builds are in the closure.
