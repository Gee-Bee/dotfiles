{ config, pkgs, llm-agents, ... }:

let
  gw = config.ai.gateway;

  opencodeConfig = pkgs.writeText "opencode.json" (builtins.toJSON {
    # Join schema URL parts with "+" to preserve the full path verbatim.
    "$schema" = "https://" + "opencode.ai" + "/config.json";
    providers.litellm = {
      name = "LiteLLM gateway";
      package = "@opencode/ai/providers/openai-compatible";
      settings = {
        baseURL = gw.baseUrl;
        # Read the master key from disk inside OpenCode so no secret needs to be exported in env.
        apiKey = "{file:${gw.masterKeyFile}}";
      };
      # Compact at 80k input (leaving 20k output) so tool bursts stay under gemini-flash's 250k TPM fallback cap.
      models = pkgs.lib.mapAttrs (_: _: {
        limit = { context = 100000; input = 80000; output = 20000; };
      }) (gw.geminiModels // gw.nimModels);
    };
    model = "litellm/${gw.buildModel}";
    agents = {
      # Cap plan at 8 steps to protect gemini-hydrogen's 20 RPD/project free-tier limit.
      plan = { model = "litellm/${gw.planModel}"; steps = 8; };
      # Allow up to 100 turns on free NIM so multi-file edits finish without forced resumes; abort manually if stuck.
      build = { model = "litellm/${gw.buildModel}"; steps = 100; };
      # Run routine helpers on fast NIM (~0.9-1.3s/turn) instead of spending Gemini's 20 RPD/project quota.
      title.model = "litellm/${gw.helperFallbackModel}";
      compaction.model = "litellm/${gw.helperFallbackModel}";
      summary.model = "litellm/${gw.helperFallbackModel}";
      # Allow 12 turns on fast NIM so read-only repo scans finish without stalling on runaway loops.
      explore = { model = "litellm/${gw.helperFallbackModel}"; steps = 12; };
    };
    permissions = [
      # OpenCode V2 allows paths outside the workspace by default; prompt explicitly instead.
      { action = "external_directory"; resource = "*"; effect = "ask"; }
    ];
  });
in
{
  # Build against this system's pkgs and allowUnfree instead of pulling a second ~1 GiB nixpkgs closure.
  nixpkgs.overlays = [ llm-agents.overlays.shared-nixpkgs ];

  # Keep config in /etc (highest precedence) so user or repo files cannot override gateway rules.
  environment.etc."opencode/opencode.json".source = opencodeConfig;
  systemd.user.tmpfiles.rules = [
    "r %h/.config/opencode/opencode.json"
  ];

  environment.systemPackages = [
    # Expose a stable `opencode` command regardless of how the V2 package names its binary.
    (pkgs.writeShellScriptBin "opencode" ''exec ${pkgs.lib.getExe pkgs.llm-agents.opencode2} "$@"'')
    pkgs.llm-agents.opencode2-desktop
  ];
}
