{ config, pkgs, ... }:

{
  # --- LOCALE & KEYBOARD ---
  i18n = {
    defaultLocale = "en_US.UTF-8";
    extraLocaleSettings = {
      LC_ADDRESS = "pl_PL.UTF-8";
      LC_IDENTIFICATION = "pl_PL.UTF-8";
      LC_MEASUREMENT = "pl_PL.UTF-8";
      LC_MONETARY = "pl_PL.UTF-8";
      LC_NAME = "pl_PL.UTF-8";
      LC_NUMERIC = "pl_PL.UTF-8";
      LC_PAPER = "pl_PL.UTF-8";
      LC_TELEPHONE = "pl_PL.UTF-8";
      LC_TIME = "pl_PL.UTF-8";
    };
  };

  # Single source of truth for the layout: systemd-localed, XKB_DEFAULT_* variables follows
  services.xserver.xkb = {
    layout = "pl";
    variant = "";
    options = "ctrl:swapcaps";
  };

  # --- LOGIN ---
  services.greetd = {
    enable = true;
    settings.default_session = {
      # command = "${pkgs.tuigreet}/bin/tuigreet --time --remember --cmd labwc";
      # Default to Umbriel; Labwc remains selectable in greeter as fallback
      command = "${pkgs.noctalia-greeter}/bin/noctalia-greeter-session  -- --session umbriel";
      user = "greeter";
    };
  };

  # Console (and thus tuigreet) follows the single xkb definition below
  console.useXkbConfig = true;

  # --- DESKTOP SERVICES ---
  security.polkit.enable = true;
  services.upower.enable = true;
  xdg.portal = {
    enable = true;
    config.common.default = "*";
  };

  fonts = {
    enableDefaultPackages = true;
    packages = [ pkgs.nerd-fonts.lilex ];
    fontconfig.defaultFonts.monospace = [ "Lilex Nerd Font Mono" ];
  };

  environment.sessionVariables = {
    GLIBC_TUNABLES = "glibc.malloc.tcache_max=65536"; # faster allocations in GUI apps
    NIXOS_OZONE_WL = "1"; # Electron/Chromium natively on Wayland — no blurry Xwayland scaling
    XKB_DEFAULT_LAYOUT = config.services.xserver.xkb.layout;
    XKB_DEFAULT_OPTIONS = config.services.xserver.xkb.options;
    XCURSOR_THEME = "Bibata-Modern-Classic";
    QT_QPA_PLATFORMTHEME = "qt6ct"; # tells Qt apps to read qt6ct/Noctalia palette
  };

  environment.systemPackages = with pkgs; [
    wl-clipboard
    bibata-cursors # consistent scaled cursor across Wayland/XWayland
    qt6Packages.qt6ct # applies Noctalia color templates to Qt6 apps
  ];
}
