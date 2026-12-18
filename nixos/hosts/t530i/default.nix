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
    battery-charge-thresholds.enable = true;
  };

  # Kanshi laptop profile inherited from hosts/default.nix.
}
