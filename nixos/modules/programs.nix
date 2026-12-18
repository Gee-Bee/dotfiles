{ config, pkgs, ... }:

{
  # --- VIRTUALIZATION & DOCKER ---
  virtualisation.docker = {
    rootless = {
      enable = true;
      setSocketVariable = true;
    };
  };

  # --- BUILT-IN PROGRAMS & SERVICES ---
  programs = {
    firefox.enable = true;
    starship.enable = true;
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
    fish = {
      enable = true;
      interactiveShellInit = ''
        set fish_greeting ""
        function devcontainer --argument-names cmd target
          set -l cli ${pkgs.devcontainer}/bin/devcontainer
          if test "$cmd" = "open"
            set -l dir (realpath (test -n "$target"; and echo "$target"; or echo .))
            set -l ws ($cli read-configuration --workspace-folder "$dir" 2>/dev/null | ${pkgs.jq}/bin/jq -er '.workspace.workspaceFolder'); or return
            code --folder-uri \
              "vscode-remote://dev-container+"(printf %s "$dir" | ${pkgs.xxd}/bin/xxd -p -c 0)"$ws" \
              2>/dev/null
          else
            $cli $argv
          end
        end
      '';
      shellAliases = {
        nix-up   = "sudo nixos-rebuild switch --flake ${config.repos.dotfiles.flakeDir}";
        nix-test = "sudo nixos-rebuild test --flake ${config.repos.dotfiles.flakeDir}";
      };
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
        set -g window-status-format " #I:#W " # inactive tab: number and name
        set -g window-status-current-format " #I:#W " # active tab, highlighted via theme colors

        # Blank spacer row above the status bar
        set -g status 2
        set -gu status-format # restore defaults, so that reloading stays idempotent
        set -gF status-format[1] "#{status-format[0]}" # -F copies the default bar by value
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
    docker-buildx
    showmethekey
    ffmpeg
    pwvucontrol
  ];
}
