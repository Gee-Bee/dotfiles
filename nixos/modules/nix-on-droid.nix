{ ... }:

{
  programs.ssh.extraConfig = ''
    # adb forward tcp:8022 tcp:8022 maps the device's 8022 onto localhost, so no
    # ip is baked in (alias survives phone swaps); User is the stable in-proot name
    Host nod
      HostName 127.0.0.1
      Port 8022
      User nix-on-droid
      # dropbear generates its host key at first boot and on app reinstall — nothing to pin
      StrictHostKeyChecking accept-new
  '';
}
