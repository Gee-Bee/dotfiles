# NixOS

Declarative workstation configurations (`t530`, `t530i`).

## Fresh install

1. Boot the NixOS live ISO, partition and mount filesystems under `/mnt` (matching `hosts/<host>/hardware-configuration.nix`, or regenerate it first).
2. Install directly from the remote flake (replace `<host>` with `t530` or `t530i`):

```bash
nixos-install --flake github:Gee-Bee/dotfiles?dir=nixos#<host>
```

3. Set the primary user password before rebooting:

```bash
nixos-enter --root /mnt -c 'passwd gb'
```

4. Reboot, log in as `gb`, and run the one-shot bootstrap command:

```bash
bootstrap
```

`bootstrap` configures Bitwarden EU, prompts for credentials, writes `~/.ssh/id_ed25519{,.pub}` from the `id_ed25519` vault item, clones the public dotfiles repo and the private secrets repo (URL read from the item's notes), and runs `make links` in the secrets repo.

## Rebuilding

```bash
nix-up    # sudo nixos-rebuild switch --flake ~/src/dotfiles/nixos
nix-test  # sudo nixos-rebuild test --flake ~/src/dotfiles/nixos
```
