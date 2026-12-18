{ config, lib, pkgs, ... }:

let
  gw = config.ai.gateway;

  # Load the gateway master key at runtime so the secret never enters the store.
  piWrapper = pkgs.writeShellScriptBin "pi" ''
    export LITELLM_API_KEY="$(cat ${gw.masterKeyFile})"
    exec ${lib.getExe pkgs.pi-coding-agent} "$@"
  '';

  piModels = builtins.toJSON {
    providers.litellm = {
      baseUrl = "http://localhost:4000/v1";
      # Standard OpenAI-compatible chat completions protocol
      api = "openai-completions";
      # Interpolated from the wrapper's env so the key itself stays out of the store.
      apiKey = "$LITELLM_API_KEY";
      # Keep the catalog 1:1 with the gateway's served models.
      models = map (id: { inherit id; contextWindow = 140000; maxTokens = 20000; })
        (gw.geminiModels ++ gw.nimModels);
    };
  };
in
{
  environment.systemPackages = [ piWrapper ];

  # /etc is the source of truth; the L+ symlink replaces any hand-edited file at login (same pattern as agents.nix).
  environment.etc."pi/models.json".text = piModels;

  # Pi applies ~/.pi/agent/AGENTS.md as user instructions across all working directories.
  systemd.user.tmpfiles.rules = [
    "L+ %h/.pi/agent/models.json - - - - /etc/pi/models.json"
    "L+ %h/.pi/agent/AGENTS.md - - - - ${config.repos.dotfiles.flakeDir}/modules/ai/AGENTS.md"
  ];
}