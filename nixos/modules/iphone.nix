{ pkgs, ... }:

{
  services.usbmuxd = {
    enable = true;
    # Explicitly use classic usbmuxd (not usbmuxd2): exposes com.apple.afc synchronously before
    # GVfs emits VolumeAdded, preventing race conditions where gio mount fails on unlocked plug-in.
    package = pkgs.usbmuxd;
  };

  # Priority 70 is mandatory: uaccess ACLs are applied by systemd's 73-seat-late.rules;
  # services.udev.extraRules runs at 99-local.rules (too late), breaking rootless usbreset.
  services.udev.packages = [
    (pkgs.writeTextFile {
      name = "iphone-udev-rules";
      destination = "/etc/udev/rules.d/70-iphone.rules";
      text = ''
        ACTION=="add|change", SUBSYSTEM=="power_supply", KERNEL=="apple_mfi_fastcharge*", ATTR{charge_type}="Fast"
        ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="05ac", TAG+="uaccess"
      '';
    })
  ];

  # HEIC photo and MOV video thumbnails in Luciole
  environment.systemPackages = with pkgs; [
    libheif
    ffmpegthumbnailer
  ];

  # GVfs auto-mounts only afc://$udid:3/ (app docs), skipping afc://$udid/ (DCIM photos).
  # On locked plug-in, wait for unlock (trusted_host_attached) and reset USB to mount DCIM & start ipheth.
  systemd.user.services.ios-automount = {
    description = "Auto-mount iOS DCIM storage and trigger USB tethering on unlock";
    wantedBy = [ "default.target" ];
    serviceConfig = {
      Restart = "always";
      RestartSec = 2;
      ExecStart = pkgs.writeShellScript "ios-automount" ''
        ${pkgs.glib}/bin/gdbus monitor --session --dest org.gtk.vfs.AfcVolumeMonitor |
        while read -r line; do
          case "$line" in *VolumeAdded*)
            udid=$(${pkgs.libimobiledevice}/bin/idevice_id -l | head -n1)
            [ -z "$udid" ] && continue # ignore stale events if unplugged before read

            # Unlocked: mounts DCIM immediately (also drains duplicate VolumeAdded events after usbreset)
            ${pkgs.glib}/bin/gio mount "afc://$udid/" 2>/dev/null && continue

            # Locked: block until Trust/unlock, then re-enumerate USB (iSerial strips UDID hyphens)
            ${pkgs.libimobiledevice}/bin/idevicenotificationproxy -u "$udid" observe com.apple.mobile.lockdown.trusted_host_attached | grep -qm1 trusted_host_attached &&
              ${pkgs.usbutils}/bin/usbreset "SN:''${udid//-}" || true
          ;; esac
        done
      '';
    };
  };
}
