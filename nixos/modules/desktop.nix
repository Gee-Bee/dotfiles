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


  # Console (and thus initrd LUKS prompt) follows the single xkb definition above
  console = {
    useXkbConfig = true;
    earlySetup = true;
  };

  # Touchpad unused. TrackPoint (ID_INPUT_POINTINGSTICK) is untouched.
  services.udev.extraRules = ''
    ACTION!="remove", SUBSYSTEM=="input", KERNEL=="event[0-9]*", ENV{ID_INPUT_TOUCHPAD}=="1", ENV{LIBINPUT_IGNORE_DEVICE}="1"
  '';

  # --- DESKTOP SERVICES ---
  security.polkit.enable = true;
  services.upower.enable = true;
  services.speechd.enable = false; # drop speech-dispatcher and its ~645 MiB mbrola-voices dependency


  fonts = {
    # Drop legacy DejaVu, FreeFont, and Unifont defaults (also strips default color emoji)
    enableDefaultPackages = false;

    packages = with pkgs; [
      # Actively maintained Swiss-inspired UI sans-serif with tight spacing for dense tabs/panels
      geist-font
      # Native monospace companion to Geist (~20 MB vs 1.1 GB for Iosevka) with Powerline glyphs
      nerd-fonts.geist-mono
      # Unicode safety net for symbols/scripts missing in Geist (provides Noto Sans & Serif)
      noto-fonts
      # Must be added explicitly since enableDefaultPackages = false removes it
      noto-fonts-color-emoji
    ];

    fontconfig = {
      # Required for color emoji rendering in Chromium and Firefox
      useEmbeddedBitmaps = true;
      defaultFonts = {
        sansSerif = [ "Geist" "Noto Sans" ];
        serif = [ "Noto Serif" ];
        monospace = [ "GeistMono Nerd Font Mono" "Noto Sans Mono" ];
        emoji = [ "Noto Color Emoji" ];
      };
    };
  };


  environment.sessionVariables = {
    GLIBC_TUNABLES = "glibc.malloc.tcache_max=65536"; # faster allocations in GUI apps
    NIXOS_OZONE_WL = "1"; # Electron/Chromium natively on Wayland — no blurry Xwayland scaling
    XKB_DEFAULT_LAYOUT = config.services.xserver.xkb.layout;
    XKB_DEFAULT_OPTIONS = config.services.xserver.xkb.options;
    XCURSOR_THEME = "Bibata-Modern-Classic";
  };

  environment.systemPackages = [
    pkgs.wl-clipboard
    # Keep only the active cursor theme (~27 MiB instead of ~322 MiB for all 12 variants).
    (pkgs.runCommand "bibata-cursors-classic" { } ''
      mkdir -p $out/share/icons
      cp -r ${pkgs.bibata-cursors}/share/icons/${config.environment.sessionVariables.XCURSOR_THEME} $out/share/icons/
    '')
  ];
}
