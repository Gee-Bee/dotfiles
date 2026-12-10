{ pkgs, ... }:

{
  programs.labwc.enable = true;

  environment.systemPackages = with pkgs; [
    noctalia
    foot
    kanshi
  ];

  environment.etc = {
    "xdg/labwc/rc.xml".source =
      pkgs.runCommand "labwc-rc.xml" { nativeBuildInputs = [ pkgs.libxml2 ]; } ''
        xmllint --noout ${./labwc.xml}
        cp ${./labwc.xml} $out
      '';

    "xdg/noctalia/config.toml".source =
      pkgs.runCommand "noctalia-config.toml" { nativeBuildInputs = [ pkgs.noctalia ]; } ''
        HOME=$TMPDIR noctalia config validate ${./noctalia.toml}
        cp ${./noctalia.toml} $out
      '';

    "xdg/labwc/autostart".text = ''
      kanshi -c /etc/kanshi/config &
      noctalia &
      foot --server &
    '';

    "xdg/foot/foot.ini".text = ''
      [main]
      shell=tmux new -A
      font=Lilex Nerd Font Mono:size=12
    '';
  };

  systemd.user.tmpfiles.rules = [
    "r %h/.local/state/noctalia/settings.toml"
    "r %h/.config/noctalia/config.toml"
    "r %h/.config/labwc/rc.xml"
    "r %h/.config/labwc/autostart"
    "r %h/.config/foot/foot.ini"
    "r %h/.config/kanshi/config"
  ];
}
