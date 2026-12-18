{ pkgs, llm-agents, ... }:

{
  imports = [
    ./litellm.nix
    ./opencode.nix
    ./freebuff.nix
    ./repomix.nix
    ./agents.nix
    ./ai-goose.nix
    ./ai-crush.nix
    ./ai-pi.nix
    ./ai-antigravity.nix
    ./ai-zat.nix
  ];

  environment.systemPackages = [
    # Expose jq on global PATH so agent shell commands do not fail with command not found.
    pkgs.jq
    # Token saver for agent shell output; the AGENTS.md rules tell agents when to use it.
    # From llm-agents' packages output (not the overlay) so it hits cache.numtide.com
    # instead of recompiling against our nixos-26.11 nixpkgs.
    llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.rtk
  ];
}