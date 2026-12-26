{ lib, pkgs, ... }:

{
  programs.git = {
    enable = true;
    package = pkgs.gitFull; # gitk
    # Identity comes from the private repo; useConfigOnly makes commits fail instead of guessing an identity.
    config = [
      { user.useConfigOnly = true; }
      { include.path = "~/.config/git/local"; }
      { core.excludesFile = "/etc/static/git/gitignore-global"; }
    ];
  };

  # Base empty file so feature modules can append ignores without leaving a dangling excludesFile if none do.
  environment.etc."git/gitignore-global".text = lib.mkDefault "";

  # Resolves inside FHS sandboxes (vscode.fhs); a direct /etc/gitconfig target dangles there.
  # Remove legacy ~/.gitconfig and expose the system gitconfig via XDG instead.
  systemd.user.tmpfiles.rules = [
    "r %h/.gitconfig"
    "L+ %h/.config/git/config - - - - /etc/static/gitconfig"
  ];
}
