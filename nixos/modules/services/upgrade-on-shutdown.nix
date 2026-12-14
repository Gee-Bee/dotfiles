{ config, pkgs, lib, primaryUser, ... }:

let
  upgradeScript = pkgs.writers.writeFishBin "upgrade-on-shutdown" ''
    # Trailing slash checks the /nix/store target mtime rather than the /run symlink created on every boot.
    test -n (${pkgs.findutils}/bin/find /run/current-system/ -maxdepth 0 -mtime -7); and exit 0
    test -d "${config.repos.dotfiles.flakeDir}"; or exit 1

    cd "${config.repos.dotfiles.flakeDir}"
    # Run as primaryUser so nix's libgit2 ownership check passes and Git commits keep user permissions.
    ${pkgs.util-linux}/bin/runuser -u ${primaryUser} -- \
      ${pkgs.nix}/bin/nix flake update --commit-lock-file; or exit 1

    # path:. bypasses libgit2 repository ownership checks when nixos-rebuild runs as root.
    ${config.system.build.nixos-rebuild}/bin/nixos-rebuild boot --flake path:.
  '';
in
{
  options.services.upgrade-on-shutdown.enable =
    lib.mkEnableOption "weekly NixOS flake upgrade on shutdown";

  config = lib.mkIf config.services.upgrade-on-shutdown.enable {
    # Weekly rebuild at shutdown is acceptable on a docked workstation — deliberately ExecStop, not a timer.
    systemd.services.upgrade-on-shutdown = {
      description = "NixOS Flake Upgrade on Shutdown";
      path = [ pkgs.git pkgs.nix ];
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      before = [ "shutdown.target" "reboot.target" "poweroff.target" ];
      conflicts = [ "shutdown.target" "reboot.target" "poweroff.target" ];
      wantedBy = [ "multi-user.target" ]; # must stay active during runtime so ExecStop fires on shutdown

      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStop = lib.getExe upgradeScript;
        TimeoutStopSec = "30min";
        # Show progress on the console during shutdown so it does not look frozen.
        StandardOutput = "journal+console";
        StandardError = "journal+console";
      };
    };
  };
}
