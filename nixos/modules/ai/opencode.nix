{ config, pkgs, llm-agents, ... }:

let
  roles = {
    plan = "gemini-4-hydrogen";
    build = "gemini-3.5-flash-lite";
    helper = "gemini-3.5-flash-lite";
  };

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
      # Cap Gemini free-tier context below the 250k input TPM limit; NIM entries use default catalog limits.
      models =
        (pkgs.lib.mapAttrs (_: _: {
          limit = { context = 100000; input = 80000; output = 20000; };
        }) gw.geminiModels)
        // (pkgs.lib.mapAttrs (_: _: { }) gw.nimModels);
    };
    model = "litellm/${roles.build}";
    # Keep OpenCode's default compaction behavior (active session model + 15k verbatim tail)
    # so summaries match the working model without shrinking the usable context window.
    agents = {
      # Cap plan at 8 steps to protect gemini-hydrogen's 20 RPD/project free-tier limit.
      plan = { model = "litellm/${roles.plan}"; steps = 8; };
      # Raise build from default 12 to 24 steps so multi-file edits finish without runaway loops.
      build = { model = "litellm/${roles.build}"; steps = 24; };
      title.model = "litellm/${roles.helper}";
      summary.model = "litellm/${roles.helper}";
      # Bound explore at 6 steps with low reasoning effort to conserve Gemini free-tier quota.
      explore = { model = "litellm/${roles.helper}"; steps = 6; reasoning_effort = "low"; };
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

  # Keep config in /etc (highest precedence) so user or project files cannot override gateway rules.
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
