{ config, pkgs, lib, ... }:

let
  cfg = config.services.battery-charge-thresholds;
  batDir = "/sys/class/power_supply/${cfg.battery}";

  setThresholds = pkgs.writers.writeFish "set-battery-thresholds" ''
    # Reset stop to 100 first so kernel never rejects start > current_stop when raising thresholds.
    echo 100 > "${batDir}/charge_control_end_threshold"
    echo ${toString cfg.start} > "${batDir}/charge_control_start_threshold"
    echo ${toString cfg.stop} > "${batDir}/charge_control_end_threshold"
  '';
in
{
  options.services.battery-charge-thresholds = {
    enable = lib.mkEnableOption "battery charge thresholds";
    battery = lib.mkOption { type = lib.types.str; default = "BAT0"; };
    start = lib.mkOption { type = lib.types.int; default = 75; };
    stop = lib.mkOption { type = lib.types.int; default = 80; };
  };

  config = lib.mkIf cfg.enable {
    systemd.services.battery-charge-thresholds = {
      description = "Set battery charge thresholds";
      # Re-apply after resume because ThinkPad EC firmware often resets thresholds on sleep.
      after = [ "multi-user.target" "suspend.target" ];
      wantedBy = [ "multi-user.target" "suspend.target" ];

      serviceConfig = {
        Type = "oneshot";
        ExecStart = setThresholds;
      };
    };
  };
}
