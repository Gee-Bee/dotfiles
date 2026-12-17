{ config, pkgs, llm-agents, ... }:

let
  gw = config.ai.gateway;

  opencodeConfig = pkgs.writeText "opencode.json" (builtins.toJSON {
    providers.litellm = {
      package = "@opencode/ai/providers/openai-compatible";
      settings = {
        baseURL = gw.baseUrl;
        # Load master key directly from disk so no secret is exposed in process environment variables.
        apiKey = "{file:${gw.masterKeyFile}}";
      };
      # Expose all gateway models directly in the OpenCode model selector.
      models = pkgs.lib.genAttrs (gw.geminiModels ++ gw.nimModels) (_: { });
    };
    # Default for all agents: the top of the ai-bench ranking in litellm.nix (0.7 s, 5/5 runs, tool calls 2/2).
    # gemini-3.5-flash was the slowest and least reliable Gemini model in that run.
    model = "litellm/gemini-3.5-flash-lite";
    agents = {
      # Planning has few steps. Hydrogen is fast when it answers but timed out in 2 of 5 bench runs;
      # if plan stalls, switch it to gemini-3.6-flash (29 s per call, reliable) in the UI.
      plan = {
        model = "litellm/gemini-4-hydrogen";
        # OpenCode V2 defaults shell to `allow` in plan mode; prompt before file writes via shell.
        permissions = map (resource: { action = "shell"; inherit resource; effect = "ask"; }) [
          "*>*" "* -i *" "*tee *"
        ];
      };
      # Keep high-frequency file searches on the fastest model even if the default above changes.
      explore.model = "litellm/gemini-3.5-flash-lite";
    };
    permissions = [
      # Require explicit confirmation before accessing paths outside the active workspace.
      { action = "external_directory"; resource = "*"; effect = "ask"; }
    ];
  });
in
{
  # Reuse system pkgs and allowUnfree instead of evaluating a duplicate nixpkgs closure.
  nixpkgs.overlays = [ llm-agents.overlays.shared-nixpkgs ];

  # Place config in /etc so project-level files cannot silently override gateway or permission rules.
  environment.etc."opencode/opencode.json".source = opencodeConfig;

  environment.systemPackages = [
    # Provide a stable `opencode` binary name regardless of upstream package naming changes.
    (pkgs.writeShellScriptBin "opencode" ''exec ${pkgs.lib.getExe pkgs.llm-agents.opencode2} "$@"'')
    pkgs.llm-agents.opencode2-desktop
  ];
}