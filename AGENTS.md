# Nix / NixOS
- Keep related options in their topic module via module merging; avoid scattering them into `configuration.nix` or `flake.nix`.
- Flake in `nixos/`; no Home Manager.
- Remove unused module args.
- Track new files with `git add -N` (flakes ignore untracked files).
- Scripts: bash via `pkgs.writeShellApplication` (`runtimeInputs`, auto-`shellcheck`); `lib.getExe` in systemd units.
- For any `environment.etc` file whose app reads a higher-priority override in `$HOME`, add `r %h/...` to `systemd.user.tmpfiles.rules`.
- Verify with syntax/`nix eval` only; never run `nixos-rebuild switch`/`test` or long builds unless asked.
- Put shell commands in Nix block comments (`/* ... */`), one per line with no leading `#`, so triple-click copies them cleanly.