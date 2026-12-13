{ config, pkgs, llm-agents, ... }:

let
  gw = config.ai.gateway;

  opencodeConfig = pkgs.writeText "opencode.json" (builtins.toJSON {
    "$schema" = "https://opencode.ai/config.json";
    providers.litellm = {
      name = "LiteLLM gateway";
      package = "@opencode/ai/providers/openai-compatible";
      settings = {
        baseURL = gw.baseUrl;
        # Read from disk by the OpenCode server, so no env var has to reach it.
        apiKey = "{file:${gw.masterKeyFile}}";
      };
      # Artificially small window: compaction starts at input limit minus buffer
      # (15% but at least 16k), i.e. around 84k, keeping per-request input low.
      models = pkgs.lib.mapAttrs (_: _: {
        limit = { context = 116000; input = 100000; output = 16000; };
      }) (gw.geminiModels // gw.nimModels);
    };
    model = "litellm/${gw.buildModel}";
    agents = {
      plan.model = "litellm/${gw.planModel}";
      build.model = "litellm/${gw.buildModel}";
      title.model = "litellm/${gw.helperModel}";
      compaction.model = "litellm/${gw.helperModel}";
      summary.model = "litellm/${gw.helperModel}";
      explore.model = "litellm/${gw.helperModel}";
    };
    permissions = [
      # V2 allows paths outside the project by default; ask instead.
      { action = "external_directory"; resource = "*"; effect = "ask"; }
    ];
  });
in
{
  # Overlay from llm-agents builds the packages against THIS system's pkgs
  # (shared libs, our allowUnfree); the flake's own packages would instead
  # drag in a second ~1 GiB nixpkgs-unstable closure.
  nixpkgs.overlays = [ llm-agents.overlays.shared-nixpkgs ];

  # System config has the highest precedence: no user or project file can override it.
  environment.etc."opencode/opencode.json".source = opencodeConfig;
  systemd.user.tmpfiles.rules = [
    "r %h/.config/opencode/opencode.json"
  ];

  environment.systemPackages = [
    # FHS wrapper also runs the generic binaries the app downloads at runtime
    # pkgs.llm-agents.claude-desktop # chat works on free accounts; project features need Pro/Max on the account
    # pkgs.llm-agents.claude-code # for repo work: terminal or a VS Code extension, not the desktop app
    # Keep the plain `opencode` command whatever the V2 package names its binary.
    (pkgs.writeShellScriptBin "opencode" ''exec ${pkgs.lib.getExe pkgs.llm-agents.opencode2} "$@"'')
    pkgs.llm-agents.opencode2-desktop
  ];
}