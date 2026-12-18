{ config, lib, pkgs, ... }:

let
  gw = config.ai.gateway;

  # Goose config lives in the wrapper, not environment.sessionVariables: PAM applies
  # those only at the next login, leaving shells from older sessions provider-less.
  # The master key is loaded at runtime so the secret never enters the store.
  gooseWrapper = pkgs.writeShellScriptBin "goose" ''
    export LITELLM_API_KEY="$(cat ${gw.masterKeyFile})"
    # Point Goose's native LiteLLM provider at the local proxy; it discovers the
    # model list from /v1/models, so no model list is configured.
    export LITELLM_HOST=http://localhost:4000
    export GOOSE_PROVIDER=litellm
    # Default model for code execution and edits.
    export GOOSE_MODEL=nvidia/nemotron-3.5-super-vl-120b-a12b
    # Auto-approve read-only operations, prompt on destructive ones.
    export GOOSE_MODE=smart_approve
    # Use env credentials instead of an OS keyring daemon.
    export GOOSE_DISABLE_KEYRING=1
    exec ${lib.getExe pkgs.goose-cli} "$@"
  '';
in
{
  # nixpkgs' goose-cli has a cache.nixos.org binary; llm-agents' newer 1.62.0 has none and compiles from source.
  environment.systemPackages = [ gooseWrapper ];

  # Goose reads global context files from ~/.config/goose/; AGENTS.md is one of its default context names.
  systemd.user.tmpfiles.rules = [
    "L+ %h/.config/goose/AGENTS.md - - - - ${config.repos.dotfiles.flakeDir}/modules/ai/AGENTS.md"
  ];
}