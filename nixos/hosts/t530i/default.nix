{
  imports = [ ./hardware-configuration.nix ];

  boot.loader.grub.device = "/dev/sda";

  # Stateful-data defaults from the initial install release; bump only after reading the release notes.
  system.stateVersion = "25.11";

  labwc.outputSetup = ''
    wlr-randr --output LVDS-1 --scale 1.5
  '';
}
