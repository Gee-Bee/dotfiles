{ config, pkgs, lib, primaryUser, ... }:

{
  options.flakeDir = lib.mkOption {
    type = lib.types.str;
    default = "/home/${primaryUser}/src/dotfiles/nixos";
    description = "Path to the NixOS flake directory.";
  };

  config = {
    boot.loader.grub.device = "/dev/sda";

    systemd.services.battery-charge-thresholds = {
      description = "Set battery charge thresholds";
      wantedBy = [ "multi-user.target" ];
      serviceConfig.Type = "oneshot";
      script = ''
        echo 45 > /sys/class/power_supply/BAT0/charge_control_start_threshold
        echo 50 > /sys/class/power_supply/BAT0/charge_control_end_threshold
      '';
    };
  };
}
