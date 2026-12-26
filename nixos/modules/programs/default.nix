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
        set -g default-shell ${pkgs.fish}/bin/fish # fish for new panes and windows
        # System bar owns clock/date, so the tmux bar keeps only state badges
        set -g status-left ""
        set -g status-right "#{?client_prefix, PREFIX ,}#{?window_zoomed_flag, ZOOM ,}#{?pane_in_mode, COPY ,}"
        # Show directory (~ for /home/<user>) plus command only when not in the default shell
        set -g window-status-format " #I:#{?#{==:#{d:pane_current_path},/home},~,#{b:pane_current_path}}#{?#{!=:#{pane_current_command},#{b:default-shell}},·#{pane_current_command},} "
        set -g window-status-current-format " #I:#{?#{==:#{d:pane_current_path},/home},~,#{b:pane_current_path}}#{?#{!=:#{pane_current_command},#{b:default-shell}},·#{pane_current_command},} "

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
