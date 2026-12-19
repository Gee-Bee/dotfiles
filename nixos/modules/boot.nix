{ pkgs, primaryUser, ... }:

{
  # --- SYSTEM CORE, BOOT & PERFORMANCE TUNING ---
  boot = {
    # mitigations=off rejected: 15-30% CPU gain not worth disabling hardware vulnerability mitigations
    kernelParams = [
      "preempt=full"
      "loglevel=4"
      "nowatchdog"
    ];
    kernelPackages = pkgs.linuxPackages_latest;
    kernel.sysctl = {
      "vm.swappiness" = 10; # swap only when RAM is nearly exhausted
      "vm.vfs_cache_pressure" = 60; # prefer reclaiming FS caches over swapping applications
      "vm.page-cluster" = 0; # no swap readahead — prevents GUI freezes when swapping on SSD
      "vm.watermark_scale_factor" = 125; # smoother reclaim under memory pressure
      "net.core.default_qdisc" = "fq"; # required by bbr
      "net.ipv4.tcp_congestion_control" = "bbr";
    };
    extraModprobeConfig = "options btusb enable_autosuspend=0"; # autosuspend drops Bluetooth audio devices
    initrd.kernelModules = [ "i915" ]; # native resolution for the initrd LUKS prompt
    plymouth.enable = true; # graphical fullscreen LUKS prompt
    blacklistedKernelModules = [
      "firewire_ohci"
      "tpm" # deprecated TPM 1.2 — init slows boot
    ];
    tmp.cleanOnBoot = true;
    loader = {
      timeout = 0;
      grub = {
        enable = true;
        configurationLimit = 10;
        # Holding Shift at power-on shows the menu; timeout=0 alone skips the key check.
        extraConfig = ''
          insmod keystatus
          if keystatus --shift; then
            set timeout=-1
          fi
        '';
      };
    };
  };

  # Required for hardware.cpu.intel.updateMicrocode (mkDefault in the hardware config) to take
  # effect — without it Intel microcode (Spectre/Meltdown fixes on Ivy Bridge) never loads.
  hardware.enableRedistributableFirmware = true;

  nix.optimise.automatic = true;
  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    trusted-users = [ primaryUser ];
  };
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };

  # systemd-coredump: no cost in normal operation, capped space (256M/dump, 512M total);
  # when disabled, the kernel instead writes raw core.<PID> dumps straight into $HOME.
  systemd.coredump = {
    enable = true;
    settings.Coredump = {
      ProcessSizeMax = "256M";
      ExternalSizeMax = "256M";
      MaxUse = "512M";
      KeepFree = "1G";
    };
  };

  # Shorter unit start/stop timeouts than the 90s default.
  systemd.settings.Manager = {
    DefaultTimeoutStartSec = "10s";
    DefaultTimeoutStopSec = "10s";
  };

  # --- MEMORY (SWAP ON SSD) & HARDWARE ---
  swapDevices = [ {
    device = "/var/lib/swapfile";
    size = 16384; # OOM safety buffer on SSD
  } ];

  hardware.graphics = {
    enable = true;
    extraPackages = with pkgs; [
      intel-vaapi-driver
    ];
  };

  # SSD block-layer tuning: kyber scheduler, no entropy contribution from disk reads
  services.udev.extraRules = ''
    ACTION=="add|change", KERNEL=="sd[a-z]*|mmcblk[0-9]*", ATTR{queue/rotational}=="0", ATTR{queue/scheduler}="kyber"
    ACTION=="add|change", KERNEL=="sd[a-z]*|mmcblk[0-9]*", ATTR{queue/rotational}=="0", ATTR{queue/add_random}="0"
  '';

  services.fstrim.enable = true;
}
