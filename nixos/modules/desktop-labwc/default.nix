{ config, lib, pkgs, ... }:

{
  options.labwc.outputSetup = lib.mkOption {
    type = lib.types.lines;
    default = "";
    description = "Host-specific wlr-randr commands, run first in the labwc autostart.";
  };

  config = {
    programs.labwc.enable = true;

    environment.systemPackages = with pkgs; [
      noctalia
      foot
      wlr-randr
    ];

    environment.etc."xdg/labwc/rc.xml".source =
      pkgs.runCommand "labwc-rc.xml" { nativeBuildInputs = [ pkgs.libxml2 ]; } ''
        xmllint --noout ${./rc.xml}
        cp ${./rc.xml} $out
      '';

    environment.etc."xdg/labwc/autostart".text = ''
      ${config.labwc.outputSetup}
      noctalia &
      foot --server &
    '';

    environment.etc."xdg/foot/foot.ini".text = ''
      [main]
      shell=tmux new -A
      font=Lilex Nerd Font Mono:size=12
    '';
  };
}
