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
    ./modules/desktop-labwc.nix
    ./modules/networking.nix
    ./modules/audio-bluetooth.nix
    ./modules/users.nix
    ./modules/programs.nix
    ./modules/ai-freebuff.nix
    ./modules/ai.nix
    ./modules/nix-on-droid.nix
    ./modules/services/upgrade-on-shutdown.nix
    ./modules/services/thumbnails-pregeneration.nix
  ];

  time.timeZone = "Europe/Warsaw";
}
