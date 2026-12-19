# Fish and starship live together because the prompt's start-time display spans both:
# the fish hooks export CMD_START, starship's env_var module shows it.
{ config, pkgs, ... }:

let
  # Shared by the fish hook and starship, so `started` is shown exactly when `took` is.
  promptMinMs = 500;
in
{
  programs = {
    starship = {
      enable = true;
      settings = {
        cmd_duration = {
          # Shared with the fish hook below (starship's default is 2000 ms).
          min_time = promptMinMs;
          show_milliseconds = true;
        };
        # $all = default modules not named here, so only the order changes (`took`, then `started`,
        # end of the first line); a hand-copied default format would go stale with new starship modules.
        format = "$all$cmd_duration$env_var$line_break$character";
        # Set by the __cmd_export hook in the fish init below.
        env_var.CMD_START = {
          format = "[@ $env_value]($style) ";
          style = "dimmed"; # follows the terminal palette (Noctalia day/night)
        };
      };
    };

    fish = {
      enable = true;
      interactiveShellInit = ''
        set fish_greeting ""
        function devcontainer --argument-names cmd target
          set -l cli ${pkgs.devcontainer}/bin/devcontainer
          if test "$cmd" = "open"
            set -l dir (realpath (test -n "$target"; and echo "$target"; or echo .))
            set -l ws ($cli read-configuration --workspace-folder "$dir" 2>/dev/null | ${pkgs.jq}/bin/jq -er '.workspace.workspaceFolder'); or return
            code --folder-uri \
              "vscode-remote://dev-container+"(printf %s "$dir" | ${pkgs.xxd}/bin/xxd -p -c 0)"$ws" \
              2>/dev/null
          else
            $cli $argv
          end
        end

        # Start time for the starship prompt (consumed by programs.starship.settings.env_var.CMD_START).
        # preexec erases the previous export, so no command ever inherits a stale CMD_START, and
        # remembers the new start; postexec exports it only for commands cmd_duration also reports.
        function __cmd_start --on-event fish_preexec
          set -e CMD_START
          set -g __cmd_t0 (date +%T.%3N)
        end
        function __cmd_export --on-event fish_postexec
          if test $CMD_DURATION -ge ${toString promptMinMs}
            set -gx CMD_START $__cmd_t0
          end
        end
      '';
      shellAliases = {
        nix-up   = "sudo nixos-rebuild switch --flake ${config.repos.dotfiles.flakeDir}";
        nix-test = "sudo nixos-rebuild test --flake ${config.repos.dotfiles.flakeDir}";
      };
    };
  };
}
