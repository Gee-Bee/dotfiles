{ pkgs, ... }:

{
  # USB communication with iOS devices
  services.usbmuxd.enable = true;

  # HEIC photo and MOV video thumbnails in Luciole
  environment.systemPackages = with pkgs; [
    libheif
    ffmpegthumbnailer
  ];

  # Auto-mount root iOS media (DCIM) whenever GVfs detects an iPhone
  systemd.user.services.ios-automount = {
    description = "Auto-mount iOS media storage (DCIM)";
    wantedBy = [ "default.target" ];
    serviceConfig = {
      Restart = "always";
      RestartSec = 2;
      ExecStart = pkgs.writeShellScript "ios-automount" ''
        ${pkgs.glib}/bin/gdbus monitor --session --dest org.gtk.vfs.AfcVolumeMonitor |
        while read -r line; do
          case "$line" in *VolumeAdded*)
            for id in $(${pkgs.libimobiledevice}/bin/idevice_id -l); do
              ${pkgs.glib}/bin/gio mount "afc://$id/" || true
            done
          ;; esac
        done
      '';
    };
  };
}
