{ config, lib, pkgs, llm-agents, ... }:

let
  gw = config.ai.gateway;

  # Load the gateway master key at runtime so the secret never enters the store.
  crushWrapper = pkgs.writeShellScriptBin "crush" ''
    export LITELLM_API_KEY="$(cat ${gw.masterKeyFile})"
    exec ${lib.getExe llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.crush} "$@"
  '';

  crushConfig = builtins.toJSON {
    providers.litellm = {
      # Use OpenAI chat completions endpoint exposed by LiteLLM
      type = "completions";
      base_url = "http://localhost:4000/v1";
      # Interpolated from the wrapper's env so the key itself stays out of the store.
      api_key = "$LITELLM_API_KEY";
      # Keep the catalog 1:1 with the gateway's served models.
      models = map (id: { inherit id; context_window = 140000; default_max_tokens = 20000; })
        (gw.geminiModels ++ gw.nimModels);
    };
    models = {
      # Primary model for complex reasoning and code generation
      large = { model = "nvidia/nemotron-3.5-super-vl-120b-a12b"; provider = "litellm"; };
      # Fast helper model for background tasks and summaries
      small = { model = "gemini-3.5-flash-lite"; provider = "litellm"; };
    };
  };
in
{
  # From llm-agents' packages output (not the overlay) so crush downloads from
  # cache.numtide.com instead of compiling vendored Go against our nixpkgs.
  environment.systemPackages = [ crushWrapper ];

  # /etc is the source of truth; the L+ symlink replaces any hand-edited file at login (same pattern as agents.nix).
  environment.etc."crush/crush.json".text = crushConfig;

  # Crush auto-loads ~/.config/crush/CRUSH.md as global cross-project context (docs: advanced/03-global-context).
  systemd.user.tmpfiles.rules = [
    "L+ %h/.config/crush/crush.json - - - - /etc/crush/crush.json"
    "L+ %h/.config/crush/CRUSH.md - - - - ${config.repos.dotfiles.flakeDir}/modules/ai/AGENTS.md"
  ];
}