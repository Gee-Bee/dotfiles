{ config, lib, primaryUser, ... }:

{
  options.repos = {
    dotfiles = {
      dir = lib.mkOption { type = lib.types.str; default = "/home/${primaryUser}/src/dotfiles"; };
      url = lib.mkOption { type = lib.types.str; default = "git@github.com:Gee-Bee/dotfiles.git"; };
      flakeDir = lib.mkOption { type = lib.types.str; readOnly = true; default = "${config.repos.dotfiles.dir}/nixos"; };
    };
    secrets.dir = lib.mkOption { type = lib.types.str; default = "/home/${primaryUser}/src/.dotfiles"; };
  };

  config = {
    boot.loader.grub.device = lib.mkDefault "/dev/sda";
    nix.settings.accept-flake-config = true;
  };
}
