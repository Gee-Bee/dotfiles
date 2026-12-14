{ config, pkgs, ... }:

{
  environment.systemPackages = [ pkgs.repomix ];

  # Symlink repo config directly so edits apply immediately without rebuilding.
  systemd.user.tmpfiles.rules = [
    "L+ %h/.config/repomix/repomix.config.json - - - - ${config.repos.dotfiles.flakeDir}/modules/ai/repomix.config.json"
  ];
}
