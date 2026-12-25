# nixos/modules/ai/opencode.nix
{ config, lib, pkgs, llm-agents, ... }:

let
  gw = config.ai.gateway;

  # From llm-agents' packages output (not the overlay) so opencode2 hits
  # cache.numtide.com instead of recompiling against our nixpkgs.
  llmAgentsPackages = llm-agents.packages.${pkgs.stdenv.hostPlatform.system};

  opencodeConfig = pkgs.writeText "opencode.json" (builtins.toJSON {
    providers.freellmapi = {
      package = "@opencode/ai/providers/openai-compatible";
      settings = {
        baseURL = gw.baseUrl;
        # Load master key directly from disk so no secret is exposed in process environment variables.
        apiKey = "{file:${gw.masterKeyFile}}";
      };
      # Named routing profiles managed in the freellmapi UI; OpenCode keeps its default context limits.
      models = {
        "auto:private" = { };
        "auto:private-heavy" = { };
        "auto:private-fast" = { };
        "auto:nonprivate" = { };
        "auto:testing" = { };
      };
    };
    model = "freellmapi/auto:private";
    agents = {
      plan.model = "freellmapi/auto:private-heavy";
      explore.model = "freellmapi/auto:private-fast";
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

  # Remove a higher-priority $HOME override so OpenCode uses the /etc config above.
  systemd.user.tmpfiles.rules = [
    "r %h/.config/opencode/opencode.json"
  ];

  environment.systemPackages = [
    # Provide a stable `opencode` binary name regardless of upstream package naming changes.
    (pkgs.writeShellScriptBin "opencode" ''exec ${lib.getExe llmAgentsPackages.opencode2} "$@"'')
    llmAgentsPackages.opencode2-desktop
  ];
}
