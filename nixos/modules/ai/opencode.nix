# nixos/modules/ai/opencode.nix
{ config, pkgs, llm-agents, ... }:

let
  gw = config.ai.gateway;

  # From llm-agents' packages output (not the overlay) so opencode2 hits
  # cache.numtide.com instead of recompiling against our nixos-26.11 nixpkgs.
  llmAgentsPackages = llm-agents.packages.${pkgs.stdenv.hostPlatform.system};

  opencodeConfig = pkgs.writeText "opencode.json" (builtins.toJSON {
    providers.litellm = {
      package = "@opencode/ai/providers/openai-compatible";
      settings = {
        baseURL = gw.baseUrl;
        # Load master key directly from disk so no secret is exposed in process environment variables.
        apiKey = "{file:${gw.masterKeyFile}}";
      };
      # Expose all gateway models directly in the OpenCode model selector.
      # Google's free tier caps input at 250k tokens/min per key and model (hydrogen returned 429 on it, quotaId
      # GenerateContentInputTokensPerModelPerMinute-FreeTier). Without a limit OpenCode assumes a 200k context and
      # compacts only near 170k, so cap the compaction window on Gemini models; NIM entries keep the defaults.
      models =
        pkgs.lib.genAttrs gw.geminiModels (_: { limit.input = 80000; })
        // pkgs.lib.genAttrs gw.nimModels (_: { });
    };
    # Default for all agents: fast and reliable in ai-bench (1.6 s, 5/5 runs, tool calls 2/2), about 3x quicker per task
    # than qwen4. qwen4 answered the read-only docs research task best and gemini-3.5-flash-lite missed answers that
    # exist in the docs; switch the default to qwen4 if quality matters more than speed.
    model = "litellm/nvidia/nemotron-3.5-super-vl-120b-a12b";
    agents = {
      # Planning has few steps; 5/5, tools 2/2, stronger than flash-lite.
      plan.model = "litellm/gemini-3-flash-preview";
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
  # Place config in /etc so project-level files cannot silently override gateway or permission rules.
  environment.etc."opencode/opencode.json".source = opencodeConfig;

  environment.systemPackages = [
    # Provide a stable `opencode` binary name regardless of upstream package naming changes.
    (pkgs.writeShellScriptBin "opencode" ''exec ${pkgs.lib.getExe llmAgentsPackages.opencode2} "$@"'')
    llmAgentsPackages.opencode2-desktop
  ];
}