{ pkgs, ... }:

{
  imports = [
    ./litellm.nix
    ./opencode.nix
    ./freebuff.nix
    ./repomix.nix
    ./agents.nix
    ./ai-antigravity.nix
  ];

  environment.systemPackages = [
    # Expose jq on global PATH so agent shell commands do not fail with command not found.
    pkgs.jq
  ];
}