{ config, pkgs, llm-agents, ... }:

{
  # nixpkgs' antigravity is the IDE (renamed antigravity-ide); llm-agents ships the agy CLI.
  # Its free plan runs on Google's own weekly quota, separate from the LiteLLM gateway's keys.
  # From llm-agents' packages output (not the overlay) so agy hits cache.numtide.com.
  environment.systemPackages = [ llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.antigravity-cli ];
}
