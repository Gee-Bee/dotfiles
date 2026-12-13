{ config, pkgs, lib, primaryUser, ... }:

{
  options = {
    flakeDir = lib.mkOption {
      type = lib.types.str;
      default = "/home/${primaryUser}/src/dotfiles/nixos";
      description = "Path to the NixOS flake directory.";
    };

    secretsDir = lib.mkOption {
      type = lib.types.str;
      default = "/home/${primaryUser}/src/.dotfiles";
      description = "Path to the private secrets directory.";
    };
  };

  config = {
    boot.loader.grub.device = "/dev/sda";
    nix.settings.accept-flake-config = true;
  };
}
