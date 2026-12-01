{ pkgs, ... }:

let
  # Read-only audit of KDE files in $HOME that shadow the /etc/xdg defaults.
  kdeAudit = pkgs.writers.writeFishBin "kde-audit" ''
    echo "## user-side overrides of /etc/xdg"
    ls -la ~/.config/{kwinrc,kdeglobals,ksmserverrc,baloofilerc,kxkbrc} 2>/dev/null
    echo "## login-time scripts and env"
    ls -la ~/.config/plasma-workspace/{env,shutdown} ~/.config/environment.d ~/.config/autostart ~/.config/systemd/user ~/.profile ~/.pam_environment 2>/dev/null
    echo "## user manager env (recreated at login)"
    systemctl --user show-environment | grep -E 'DRI_|KWIN_|MESA_|LIBVA_|QT_|GDK_|__GL'
    echo "## fish universal vars"
    set --universal
  '';
in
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
  services.xserver.xkb = {
    layout = "pl";
    variant = "";
  };

  # --- GRAPHICAL INTERFACE (PLASMA 6, WAYLAND) ---
  # Plasma is Wayland-only from 6.8 ("plasmax11" is gone); X11 apps run through Xwayland.
  # SDDM's Wayland greeter (kwin) reads the xkb layout from systemd-localed (--locale1), which
  # is fed by services.xserver.xkb, so no X server is needed.
  # KWin needs no GPU hints: it picks card0 (Intel iGPU, i915 loads in initrd) and composites
  # there; the NVS 5400M (nouveau) only scans out the external outputs. Do NOT export
  # KWIN_DRM_DEVICES / DRI_PRIME — a stale ~/.config/plasma-workspace/env script that put
  # nouveau first hung Chrome/Electron and garbled the external screens.
  services.displayManager.sddm.enable = true;
  services.displayManager.sddm.wayland.enable = true;
  services.desktopManager.plasma6.enable = true;

  # --- GRAPHICAL ENV OPTIMIZATIONS (NO BALOO INDEXING) ---
  environment.sessionVariables = {
    GLIBC_TUNABLES = "glibc.malloc.tcache_max=65536"; # faster allocations in GUI apps
    NIXOS_OZONE_WL = "1"; # Electron/Chromium natively on Wayland — no blurry Xwayland scaling at 1.25
  };
  environment.etc."xdg/baloofilerc".text = "[Basic Settings]\nIndexing-Enabled=false\n";

  # KWin defaults tuned for the weak iGPU (Intel HD 4000). A user-side ~/.config/kwinrc
  # overrides these keys — remove the user-side file in ~/.config; kde-audit lists them.
  environment.etc."xdg/kwinrc".text = ''
    [Plugins]
    # the two heaviest effects on this iGPU
    blurEnabled=false
    contrastEnabled=false
    # cosmetic, no usability impact
    wobblywindowsEnabled=false
    magiclampEnabled=false
    slideEnabled=false

    [TabBox]
    # 1 = OnlyCurrentScreenClients: Alt+Tab limited to windows on the active screen
    MultiScreenMode=1

    [Desktops]
    # Explicit layout — session restore needs an unambiguous desktop topology
    Number=2
    Rows=2
  '';

  # Default animation speed: 0 = instant, 1 = Plasma standard.
  # Display scale is not set here: on Wayland it is per output, stored in
  # ~/.config/kwinoutputconfig.json (System Settings → Display).
  environment.etc."xdg/kdeglobals".text = ''
    [KDE]
    AnimationDurationFactor=0.5

    [KFileDialog Settings]
    Automatically select filename extension=true
    Show Preview=false
    # A user-side ~/.config/kdeglobals overrides these (KDE defaults: Name/false) —
    # remove the user-side file in ~/.config; kde-audit lists them.
    Breadcrumb Navigation=true
    Sort by=Date
  '';

  # Explicit previous-session restore; a user-side ~/.config/ksmserverrc overrides this key —
  # remove the user-side file in ~/.config; kde-audit lists them. Wayland restore stays partial.
  environment.etc."xdg/ksmserverrc".text = ''
    [General]
    loginMode=restorePreviousLogout
  '';

  environment.systemPackages = [ kdeAudit ];
}