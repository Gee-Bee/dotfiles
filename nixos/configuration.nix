{ ... }:

let
  primaryUser = "gb";
in
{
  nixpkgs.config.allowUnfree = true;

  _module.args.primaryUser = primaryUser;

  imports = [
    ./modules/boot.nix
    ./modules/desktop.nix
    ./modules/desktop-noctalia
    ./modules/networking.nix
    ./modules/audio-bluetooth.nix
    ./modules/users.nix
    ./modules/programs.nix
    ./modules/ai-litellm.nix
    ./modules/ai-freebuff.nix
    ./modules/ai.nix
    ./modules/iphone.nix
    ./modules/nix-on-droid.nix
    ./modules/services/battery-charge-thresholds.nix
    ./modules/services/thumbnails-pregeneration.nix
    ./modules/services/upgrade-on-shutdown.nix
  ];

  time.timeZone = "Europe/Warsaw";
}
