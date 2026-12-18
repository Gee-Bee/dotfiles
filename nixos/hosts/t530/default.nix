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

  # Laptop panel is offset down so its bottom edge lines up with the taller external screens.
  # Base laptop profile comes from hosts/default.nix; docked profile adds external monitors.
  environment.etc."kanshi/config".text = ''
    profile laptop {
      output LVDS-1 enable scale 1.5 position 0,0
    }

    profile docked {
      output LVDS-1 enable scale 1.5 position 0,144
      output DP-2 enable mode 1920x1080@74.973Hz scale 1.25 position 1280,0
      output DP-3 enable mode 1920x1080@74.973Hz scale 1.25 position 2816,0
    }
  '';
}
