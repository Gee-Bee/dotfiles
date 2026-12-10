{
  imports = [
    ../default.nix
    ./hardware-configuration.nix
  ];

  # Stateful-data defaults from the initial install release; bump only after reading the release notes.
  system.stateVersion = "25.11";

  environment.etc."kanshi/config".text = ''
    profile laptop {
      output LVDS-1 enable scale 1.5 position 0,0
    }
  '';
}
