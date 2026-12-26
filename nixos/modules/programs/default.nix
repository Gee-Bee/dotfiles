{ pkgs, ... }:

{
  imports = [ ./fish-starship.nix ./git.nix ./tmux.nix ];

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
  };

  environment.etc."opt/chrome/policies/managed/restore-session.json".text = builtins.toJSON {
    RestoreOnStartup = 1; # restore last session
  };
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
