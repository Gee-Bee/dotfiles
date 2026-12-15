{ config, lib, pkgs, primaryUser, ... }:

# Ly autologin: one LUKS passphrase unlocks the disk, the session and the oo7 keyring.
# Needs a LUKS root (passphrase cached by systemd-cryptsetup). Host-local for now;
# when a second host needs it, move it to a shared opt-in location.
#
# Why not greetd + noctalia-greeter (checked on greetd 0.10.3, noctalia-greeter 1.7.1):
#  - greetd initial_session skips pam_authenticate, so pam_oo7 never captures the password;
#  - noctalia-greeter sends create_session only after a manual password submit, no auto-submit;
#  - the only workarounds are a custom greetd IPC client or patching upstream; both rejected:
#    too much code to maintain, and a stale patch would silently break upgrade-on-shutdown.
# Revisit if greetd authenticates initial_session, or noctalia-greeter can auto-submit
# after a prompt-less PAM success.
{
  assertions = [{
    assertion = config.boot.initrd.luks.devices ? cryptroot;
    message = "ly-autologin needs a LUKS root: without it autologin has no disk-encryption factor.";
  }];

  services.greetd.enable = lib.mkForce false;

  services.displayManager = {
    ly = {
      enable = true;
      x11Support = false; # Umbriel and Labwc are Wayland-only
    };
    autoLogin = {
      enable = true;
      user = primaryUser;
    };
    defaultSession = "umbriel";
  };

  # pam_systemd_loadkey must reach the root keyring, where the LUKS passphrase is cached for 2.5 min.
  systemd.services.display-manager.serviceConfig.KeyringMode = "inherit";

  # Inject before permit, the last rule of the ly-autologin auth stack:
  # load the passphrase as authtok, then let pam_oo7 capture it for the session phase.
  security.pam.services.ly-autologin.rules.auth = {
    systemd_loadkey = {
      order = config.security.pam.services.ly-autologin.rules.auth.permit.order - 5;
      control = "optional";
      modulePath = "${config.systemd.package}/lib/security/pam_systemd_loadkey.so";
    };
    oo7 = {
      order = config.security.pam.services.ly-autologin.rules.auth.permit.order - 2;
      control = "optional";
      modulePath = "${pkgs.oo7-pam}/lib/security/pam_oo7.so";
    };
  };
}
