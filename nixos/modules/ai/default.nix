{ pkgs, ... }:

{
  imports = [
    ./litellm.nix
    ./opencode.nix
    ./freebuff.nix
    ./repomix.nix
  ];

  environment.systemPackages = with pkgs; [
    # Expose jq on global PATH so agent shell commands do not fail with command not found.
    jq
  ];
}