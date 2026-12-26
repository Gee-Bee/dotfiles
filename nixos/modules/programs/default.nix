{ pkgs, ... }:

{
  imports = [ ./fish-starship.nix ];

  # --- VIRTUALIZATION & DOCKER ---
  virtualisation.docker = {
    rootless = {
      enable = true;
      setSocketVariable = true;
    };
  };

  # --- BUILT-IN PROGRAMS & SERVICES ---
  programs = {
    firefox = {
      enable = true;
      # Also read by firefox-devedition via /etc/firefox/policies/policies.json
      policies.Preferences."browser.startup.page" = {
        Value = 3; # resume previous browser session
        Status = "default";
      };
    };
    gnupg.agent = {
      enable = true;
      pinentryPackage = pkgs.pinentry-qt;
    };
    ssh = {
      # plain ssh-agent, SSH kept out of gpg-agent (duplicated keys + TTLs)
      startAgent = true;
      extraConfig = "AddKeysToAgent yes"; # key loads into the agent on first use
    };
    neovim = {
      enable = true;
      defaultEditor = true;
      viAlias = true;
      vimAlias = true;
    };
    tmux = {
      enable = true;
      baseIndex = 1;
      escapeTime = 10; # module default of 500 ms delays Esc in neovim
      terminal = "tmux-256color"; # module default "screen" lacks italics
      historyLimit = 20000; # module default of 2000 lines is short for build logs
      plugins = with pkgs.tmuxPlugins; [
        resurrect
      ];
      extraConfig = ''
        # Stable path avoids a dangling /nix/store reference in a running server after nix-up + GC
        set -g default-shell /run/current-system/sw/bin/fish
        # Keep wl-copy/wl-paste working if the compositor restarts without killing the tmux server
        set -ga update-environment WAYLAND_DISPLAY
        # System bar owns clock/date, so the tmux bar keeps only state badges
        set -g status-left ""
        # Color state badges from Noctalia's palette; fall back to reverse video before the theme loads
        set -g status-right "#{?client_prefix,#{?@noctalia_primary,#[bg=#{@noctalia_primary} fg=#{@noctalia_on_primary} bold],#[reverse]} PREFIX #[default],}#{?window_zoomed_flag,#{?@noctalia_tertiary_container,#[bg=#{@noctalia_tertiary_container} fg=#{@noctalia_on_tertiary_container} bold],#[reverse]} ZOOM #[default],}#{?pane_in_mode,#{?@noctalia_secondary_container,#[bg=#{@noctalia_secondary_container} fg=#{@noctalia_on_secondary_container} bold],#[reverse]} COPY #[default],}"
        # Automatic rename shows directory + command; status-interval 2 prevents stale paths; #W keeps manual renames (Ctrl+b ,) working
        set -g status-interval 2
        set -g automatic-rename-format "#{?#{==:#{pane_current_path},/},/,#{?#{==:#{d:pane_current_path},/home},~,#{b:pane_current_path}}}#{?#{!=:#{pane_current_command},#{b:default-shell}},·#{pane_current_command},}"
        set -g window-status-format " #I:#W "
        set -g window-status-current-format " #I:#W "
        # New windows and splits open in the current pane's directory
        bind c new-window -c "#{pane_current_path}"
        bind '"' split-window -v -c "#{pane_current_path}"
        bind % split-window -h -c "#{pane_current_path}"

        # Blank spacer row above the status bar
        set -g status 2
        set -gu status-format # restore defaults, so that reloading stays idempotent
        # Workaround: Noctalia's tmux theme styles `last` bold/bright like `current` and loads after /etc/tmux.conf
        # (no after-source-file hook), so rewrite status-format[1] to read window-status-style instead.
        set -gF status-format[1] "#{s|window-status-last-style|window-status-style|:status-format[0]}" # -F copies & rewrites once
        set -g status-format[0] "#[fill=terminal]" # terminal background, not status-style
        set -g message-line 1 # keep prompts and messages on the bar row
        set -g renumber-windows on # no gaps after closing a window (base-index is 1)
        set -g focus-events on # forward focus events to neovim
      '';
    };
  };
  programs.git = {
    enable = true;
    package = pkgs.gitFull; # gitk
    # Passing a list preserves the exact section order in /etc/gitconfig
    config = [
      {
        user.name = "Grzegorz Bunia";
        user.email = "g.bunia@american-systems.pl";
      }
      {
        # Resolves inside FHS sandboxes (vscode.fhs); a direct /etc/git path dangles there.
        includeIf = {
          "hasconfig:remote.*.url:git@github.com:Gee-Bee/**"        = { path = "/etc/static/git/config.private"; };
          "hasconfig:remote.*.url:https://github.com/Gee-Bee/**"    = { path = "/etc/static/git/config.private"; };
        };
      }
      {
        # /etc/git is not visible inside FHS sandboxes; /etc/static is.
        core.excludesFile = "/etc/static/git/gitignore-global";
      }
    ];
  };
  environment.etc."opt/chrome/policies/managed/restore-session.json".text = builtins.toJSON {
    RestoreOnStartup = 1; # restore last session
  };
  environment.etc."git/gitignore-global".text = ''
    .freebuff/
  '';
  environment.etc."git/config.private".text = ''
    [user]
    	name = Gee-Bee
    	email = greg.bunia@gmail.com
  '';
  # Resolves inside FHS sandboxes (vscode.fhs); a direct /etc/gitconfig target dangles there.
  systemd.user.tmpfiles.rules = [
    "L+ %h/.gitconfig - - - - /etc/static/gitconfig"
  ];

  # --- SYSTEM PACKAGES ---
  environment.systemPackages = with pkgs; [
    htop
    gnumake
    vscode.fhs
    firefox-devedition
    google-chrome
    lshw
    remmina
    mpv
    vokoscreen-ng
    postman
    android-tools
    scrcpy
    pass qtpass
    jq yq-go
    docker-buildx
    showmethekey
    ffmpeg
    pwvucontrol
    safeeyes
  ];
}
