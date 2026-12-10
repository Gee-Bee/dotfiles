{ config, pkgs, lib, luciole, ... }:

{
  programs.labwc.enable = true;

  services = {
    gvfs.enable = true; # trash and virtual mounts in Luciole
    udisks2.enable = true; # removable media backend (CD/DVD, USB)
    oo7.enable = true; # lightweight Secret Service daemon
  };

  security.polkit.enable = true;

  environment.systemPackages = with pkgs; [
    noctalia
    foot
    kanshi
    adw-gtk3 # matches Noctalia GTK color templates
    lxqt.lxqt-policykit # graphical Polkit prompt agent for Labwc
    poppler-utils # PDF previews and thumbnails in Luciole
    bubblewrap # sandboxes external thumbnailers in Luciole
    luciole.packages.${pkgs.stdenv.hostPlatform.system}.default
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
      lxqt-policykit-agent &
    '';

    "xdg/foot/foot.ini".text = ''
      [main]
      shell=tmux new -A
      font=Lilex Nerd Font Mono:size=12
    '';
  };

  # Ensure user-level overrides never shadow declarative /etc configs.
  systemd.user.tmpfiles.rules = [
    "r %h/.local/state/noctalia/settings.toml"
    "r %h/.config/noctalia/config.toml"
    "r %h/.config/labwc/rc.xml"
    "r %h/.config/labwc/autostart"
    "r %h/.config/foot/foot.ini"
    "r %h/.config/kanshi/config"
  ];
}
