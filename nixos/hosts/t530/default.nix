{
  imports = [
    ../default.nix
    # NVS 5400M is Fermi: legacy_470 dropped it and legacy_390 (the correct branch) has been
    # broken in nixpkgs for years — nouveau with default videoDrivers is the only workable option.
    ./hardware-configuration.nix
    ./luks.nix
    ./greetd.nix
  ];

  # Stateful-data defaults from the initial install release; bump only after reading the release notes.
  system.stateVersion = "24.05";

  services = {
    upgrade-on-shutdown.enable = true;
    battery-charge-thresholds.enable = true;
  };
}
