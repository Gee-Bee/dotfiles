{
  imports = [
    ../default.nix
    ./hardware-configuration.nix
    ./luks.nix
    ./ly-autologin.nix
  ];

  # Stateful-data defaults from the initial install release; bump only after reading the release notes.
  system.stateVersion = "25.11";

  services = {
    upgrade-on-shutdown.enable = false;
    battery-charge-thresholds = { enable = true; start = 45; stop = 50; };
  };

  environment.etc."kanshi/config".text = ''
    profile laptop {
      output LVDS-1 enable scale 1.5 position 0,0
    }
  '';
}
