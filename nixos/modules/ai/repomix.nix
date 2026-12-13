{ config, pkgs, ... }:

{
  environment.systemPackages = [ pkgs.repomix ];

  # Symlink repo config directly so edits apply immediately without rebuilding.
  systemd.user.tmpfiles.rules = [
    "L+ %h/.config/repomix/repomix.config.json - - - - ${config.flakeDir}/modules/ai/repomix.config.json"
  ];
}
