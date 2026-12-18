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

    # Kanshi config shared by all hosts: laptop (internal panel) profile.
    # t530 adds docked (external monitors) in its own default.nix.
    environment.etc."kanshi/config".text = ''
      profile laptop {
        output LVDS-1 enable scale 1.5 position 0,0
      }
    '';
  };
}
