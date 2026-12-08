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
  console.keyMap = "pl2";

  # Single source of truth for the layout: SDDM reads it via systemd-localed,
  # compositors via the XKB_DEFAULT_* variables below.
  services.xserver.xkb = {
    layout = "pl";
    variant = "";
    options = "ctrl:swapcaps";
  };

  # --- DISPLAY MANAGER ---
  services.displayManager.sddm = {
    enable = true;
    wayland.enable = true;
  };

  # --- DESKTOP SERVICES ---
  security.polkit.enable = true;
  services.upower.enable = true;
  xdg.portal = {
    enable = true;
    config.common.default = "*";
  };

  fonts = {
    packages = [ pkgs.nerd-fonts.lilex ];
    fontconfig.defaultFonts.monospace = [ "Lilex Nerd Font Mono" ];
  };

  environment.sessionVariables = {
    GLIBC_TUNABLES = "glibc.malloc.tcache_max=65536"; # faster allocations in GUI apps
    NIXOS_OZONE_WL = "1"; # Electron/Chromium natively on Wayland — no blurry Xwayland scaling
    XKB_DEFAULT_LAYOUT = config.services.xserver.xkb.layout;
    XKB_DEFAULT_OPTIONS = config.services.xserver.xkb.options;
  };
}
