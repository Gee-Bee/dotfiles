{ pkgs, ... }:

{
  programs.labwc.enable = true;

  environment.systemPackages = with pkgs; [
    noctalia
    foot
    kanshi
  ];

  environment.etc."xdg/labwc/rc.xml".source =
    pkgs.runCommand "labwc-rc.xml" { nativeBuildInputs = [ pkgs.libxml2 ]; } ''
      xmllint --noout ${./rc.xml}
      cp ${./rc.xml} $out
    '';

  environment.etc."xdg/labwc/autostart".text = ''
    kanshi -c /etc/kanshi/config &
    noctalia &
    foot --server &
  '';

  environment.etc."xdg/foot/foot.ini".text = ''
    [main]
    shell=tmux new -A
    font=Lilex Nerd Font Mono:size=12
  '';
}
