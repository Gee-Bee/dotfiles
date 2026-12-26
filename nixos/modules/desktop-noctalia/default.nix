{ config, pkgs, primaryUser, luciole, umbriel, ... }:

{
  imports = [
    umbriel.nixosModules.default
    ./ly-autologin.nix
  ];

  programs.umbriel.enable = true;
  programs.labwc.enable = true; # fallback Wayland session selectable in greeter

  hardware.i2c.enable = true; # loads i2c-dev and grants i2c group access to /dev/i2c-* for DDC/CI
  users.users.${primaryUser}.extraGroups = [ "i2c" ]; # rootless Noctalia can communicate with external monitors via ddcutil

  services = {
    gvfs.enable = true; # trash and virtual mounts in Luciole
    udisks2.enable = true; # removable media backend (CD/DVD, USB)
    oo7.enable = true; # lightweight Secret Service daemon
  };

  xdg.portal = {
    enable = true;
    # Registers luciole.portal for FileChooser (also exposes luciole binary and .desktop)
    extraPortals = [ luciole.packages.${pkgs.stdenv.hostPlatform.system}.default ];
    config.common = {
      default = [ "umbriel" "wlr" "gtk" ];
      "org.freedesktop.impl.portal.FileChooser" = [ "luciole" "gtk" ];
      "org.freedesktop.impl.portal.Secret" = [ "oo7" ];
    };
  };

  environment.sessionVariables = {
    QT_QPA_PLATFORMTHEME = "qt6ct"; # tells Qt6 apps to read qt6ct/Noctalia palette
  };

  environment.systemPackages = with pkgs; [
    noctalia
    ddcutil # Noctalia's backend for external monitor brightness via DDC/CI
    foot
    adw-gtk3 # matches Noctalia GTK color templates
    kdePackages.qt6ct # applies Noctalia color templates to Qt6 apps
    kdePackages.breeze # rounded Qt6 widget style
    poppler-utils # PDF previews and thumbnails in Luciole
    bubblewrap # sandboxes external thumbnailers in Luciole
  ];

  environment.etc = {
    # Reference configs exposed in /etc for [include] and Ctrl+Click inspection in VS Code
    "xdg/umbriel/defaults.toml".source =
      "${umbriel.packages.${pkgs.stdenv.hostPlatform.system}.default}/share/umbriel/config.toml";
    "xdg/labwc/defaults.xml".source =
      "${pkgs.labwc}/share/doc/labwc/rc.xml.all";

    # Bridge XCURSOR_THEME from desktop.nix (var expansion in toml only in [include])
    "xdg/umbriel/nix.toml".text = ''
      [input.cursor]
      theme = "${config.environment.sessionVariables.XCURSOR_THEME}"
    '';

    # Startup services for fallback Labwc session (Umbriel uses its own autostart)
    "xdg/labwc/autostart".text = ''
      noctalia &
      foot --server &
    '';

    # Built-in foot template rendered twice: foot switches palettes on a signal
    "xdg/noctalia/foot-theme.ini".source = pkgs.runCommand "noctalia-foot-theme.ini" { } ''
      {
        printf '[main]\ninitial-color-theme={{ mode }}\n'
        for m in dark light; do
          sed "s/colors-dark/colors-$m/; s/\.default\./.$m./g" \
            ${pkgs.noctalia}/share/noctalia/assets/templates/foot/foot
        done
      } > $out
    '';

    "xdg/foot/foot.ini".text = ''
      include=/home/${primaryUser}/.config/foot/themes/noctalia-dual

      [main]
      shell=tmux new -A
      font=${builtins.head config.fonts.fontconfig.defaultFonts.monospace}:size=12
      pad=8x8x8x2 # dropdown terminal: breathing room between text and screen edges

      [colors-dark]
      alpha=0.7

      [colors-light]
      alpha=0.7
    '';

    # Unpatched qt6ct lacks KColorScheme icon recoloring for Breeze; Adwaita keeps menu/toolbar icons
    # readable in both themes, while hiding hardcoded dark Breeze standard button icons.
    "xdg/qt6ct/qt6ct.conf".text = ''
      [Appearance]
      color_scheme_path=/home/${primaryUser}/.config/qt6ct/colors/noctalia.conf
      custom_palette=true
      icon_theme=Adwaita
      style=Breeze

      [Interface]
      dialog_buttons_have_icons=false
    '';

  };

  # Writable Chrome policy file for the Noctalia chromium-based template; "f" keeps its content
  systemd.tmpfiles.settings."10-noctalia-chrome"."/etc/opt/chrome/policies/managed/noctalia-color.json".f = {
    user = primaryUser;
    group = "users";
    mode = "0644";
    argument = "{}";
  };

  # Symlink repo configs for live edits; remove user overrides for /etc-managed files
  systemd.user.tmpfiles.rules =
    let dir = "${config.repos.dotfiles.flakeDir}/modules/${builtins.baseNameOf ./.}"; in [
      "r %h/.local/state/noctalia/settings.toml"
      "r %h/.config/foot/foot.ini"
      "L+ %h/.config/noctalia/config.toml - - - - ${dir}/noctalia.toml" # auto-reloads on save
      "R! %h/.config/umbriel" # replace directory with symlink so [include] resolves in repo
      "L+ %h/.config/umbriel - - - - ${dir}/umbriel" # auto-reloads on save
      "R! %h/.local/share/noctalia/plugins"
      "R! %h/.config/noctalia/plugins"
      "R! %h/.local/state/noctalia/plugins"
      "L+ %h/.config/labwc/rc.xml - - - - ${dir}/labwc.xml" # reload with: labwc --reconfigure
      "r %h/.config/qt6ct/qt6ct.conf"
      # Pre-seed the source line so Noctalia's apply.sh sees the include it expects;
      # cmp -s then treats the file as unchanged, so rebuilds never wipe appends to it
      "f %h/.config/tmux/tmux.conf 0644 - - - source-file -q \"~/.config/tmux/themes/noctalia.conf\"\n"
    ];
}
