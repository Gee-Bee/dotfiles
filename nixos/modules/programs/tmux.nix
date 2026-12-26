{ pkgs, ... }:

{
  programs.tmux = {
    enable = true;
    baseIndex = 1;
    escapeTime = 10; # module default of 500 ms delays Esc in neovim
    terminal = "tmux-256color"; # module default "screen" lacks italics
    historyLimit = 20000; # module default of 2000 lines is short for build logs
    plugins = with pkgs.tmuxPlugins; [
      resurrect
    ];
    extraConfig = builtins.readFile ./tmux.conf;
  };
}
