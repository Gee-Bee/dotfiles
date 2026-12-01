{ pkgs, ... }:

let
  # Restores per-user KDE config to the /etc/xdg system defaults; run from a TTY after logout.
  # Extra files: kde-reset plasma-org.kde.plasma.desktop-appletsrc
  # (kwinoutputconfig.json — monitor scale/layout — is deliberately NOT reset)
  kdeReset = pkgs.writers.writeFishBin "kde-reset" ''
    ${pkgs.procps}/bin/pgrep -x plasmashell >/dev/null
    and echo "Plasma działa — uruchom z TTY."
    and exit 1

    set backup "$HOME/.config/kde-backup/"(${pkgs.coreutils}/bin/date +%Y%m%d-%H%M%S)
    ${pkgs.coreutils}/bin/mkdir -p "$backup"; or exit 1

    for f in kwinrc kdeglobals ksmserverrc baloofilerc $argv
      set path "$HOME/.config/$f"
      test -e "$path"; and ${pkgs.coreutils}/bin/mv "$path" "$backup/"
    end

    test -d "$HOME/.config/session"
    and ${pkgs.coreutils}/bin/mv "$HOME/.config/session" "$backup/"

    echo "Przeniesione do $backup — zaloguj się ponownie."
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
  # xserver stays enabled for the xkb layout and the SDDM greeter.
  # KWin needs no GPU hints: it picks card0 (Intel iGPU, i915 loads in initrd) and composites
  # there; the NVS 5400M (nouveau) only scans out the external outputs. Do NOT export
  # KWIN_DRM_DEVICES / DRI_PRIME — a stale ~/.config/plasma-workspace/env script that put
  # nouveau first hung Chrome/Electron and garbled the external screens.
  services.xserver.enable = true;
  services.displayManager.sddm.enable = true;
  services.desktopManager.plasma6.enable = true;
  services.displayManager.defaultSession = "plasma";

  # --- GRAPHICAL ENV OPTIMIZATIONS (NO BALOO/AKONADI INDEXING) ---
  environment.sessionVariables = {
    GLIBC_TUNABLES = "glibc.malloc.tcache_max=65536"; # faster allocations in GUI apps
    NIXOS_OZONE_WL = "1"; # Electron/Chromium natively on Wayland — no blurry Xwayland scaling at 1.25
  };
  environment.extraInit = "export AKONADI_INSTANCE_SERVER_SELF_START=false\n"; # keep Akonadi from self-starting (PIM unused)
  environment.etc."xdg/baloofilerc".text = "[Basic Settings]\nIndexing-Enabled=false\n";

  # KWin defaults tuned for the weak iGPU (Intel HD 4000). A user-side ~/.config/kwinrc
  # overrides these keys; kde-reset restores them.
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
    # Lost on kde-reset (KDE defaults: Name/false)
    Breadcrumb Navigation=true
    Sort by=Date
  '';

  # Explicit previous-session restore. A user-side ~/.config/ksmserverrc overrides this key —
  # kde-reset removes it. Wayland session restore is still partial: windows may not return
  # to their saved desktops.
  environment.etc."xdg/ksmserverrc".text = ''
    [General]
    loginMode=restorePreviousLogout
  '';

  environment.systemPackages = [ kdeReset ];
}