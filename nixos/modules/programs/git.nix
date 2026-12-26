{ pkgs, ... }:

{
  programs.git = {
    enable = true;
    package = pkgs.gitFull; # gitk
    # Passing a list preserves the exact section order in /etc/gitconfig
    config = [
      {
        user.name = "Grzegorz Bunia";
        user.email = "g.bunia@american-systems.pl";
      }
      {
        # Resolves inside FHS sandboxes (vscode.fhs); a direct /etc/git path dangles there.
        includeIf = {
          "hasconfig:remote.*.url:git@github.com:Gee-Bee/**"        = { path = "/etc/static/git/config.private"; };
          "hasconfig:remote.*.url:https://github.com/Gee-Bee/**"    = { path = "/etc/static/git/config.private"; };
        };
      }
      {
        # /etc/git is not visible inside FHS sandboxes; /etc/static is.
        core.excludesFile = "/etc/static/git/gitignore-global";
      }
    ];
  };

  environment.etc = {
    "git/gitignore-global".text = ''
      .freebuff/
    '';
    "git/config.private".text = ''
      [user]
      	name = Gee-Bee
      	email = greg.bunia@gmail.com
    '';
  };

  # Resolves inside FHS sandboxes (vscode.fhs); a direct /etc/gitconfig target dangles there.
  systemd.user.tmpfiles.rules = [
    "L+ %h/.gitconfig - - - - /etc/static/gitconfig"
  ];
}
