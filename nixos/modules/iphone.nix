{ pkgs, ... }:

{
  services.usbmuxd.enable = true;

  # HEIC photo and MOV video thumbnails in Luciole
  environment.systemPackages = with pkgs; [
    libheif
    ffmpegthumbnailer
  ];

  # Enable higher USB charging current (Fast instead of 500mA Trickle) for iOS devices
  services.udev.extraRules = ''
    ACTION=="add|change", SUBSYSTEM=="power_supply", KERNEL=="apple_mfi_fastcharge*", ATTR{charge_type}="Fast"
  '';

  # Mount DCIM and re-enumerate USB (for ipheth tethering) on plug-in or unlock
  systemd.user.services.ios-automount = {
    description = "Auto-mount iOS storage and trigger USB tethering on unlock";
    wantedBy = [ "default.target" ];
    serviceConfig = {
      Restart = "always";
      RestartSec = 2;
      ExecStart = pkgs.writeShellScript "ios-automount" ''
        ${pkgs.glib}/bin/gdbus monitor --session --dest org.gtk.vfs.AfcVolumeMonitor |
        while read -r line; do
          case "$line" in *VolumeAdded*)
            udid=$(${pkgs.libimobiledevice}/bin/idevice_id -l | head -n1)
            [ -z "$udid" ] && continue
            ${pkgs.glib}/bin/gio mount "afc://$udid/" 2>/dev/null && continue
            ${pkgs.libimobiledevice}/bin/idevicenotificationproxy -u "$udid" observe com.apple.mobile.lockdown.trusted_host_attached | grep -qm1 trusted_host_attached &&
              ${pkgs.usbutils}/bin/usbreset "SN:''${udid//-}" || true
          ;; esac
        done
      '';
    };
  };
}
