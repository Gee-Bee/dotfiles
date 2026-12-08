{
  imports = [ ./hardware-configuration.nix ];

  boot.loader.grub.device = "/dev/sda";

  # Stateful-data defaults from the initial install release; bump only after reading the release notes.
  system.stateVersion = "24.05";

  # Laptop panel is offset down so its bottom edge lines up with the taller external screens.
  labwc.outputSetup = ''
    wlr-randr --output LVDS-1 --scale 1.5 --pos 0,144
    wlr-randr --output DP-2 --mode 1920x1080@74.973Hz --scale 1.25 --pos 1280,0 2>/dev/null || true
    wlr-randr --output DP-3 --mode 1920x1080@74.973Hz --scale 1.25 --pos 2816,0 2>/dev/null || true
  '';
}
