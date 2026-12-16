{ config, ... }:

{
  # Symlink global agent instructions directly from the dotfiles checkout (same pattern as repomix.nix)
  # so OpenCode V2 reloads updates immediately across sessions and after compaction.
  systemd.user.tmpfiles.rules = [
    "L+ %h/.config/opencode/AGENTS.md - - - - ${config.repos.dotfiles.flakeDir}/modules/ai/AGENTS.md"
  ];
}
