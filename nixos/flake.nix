{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    # Provides opencode; packages expose a single hard-coded version per
    # commit, bumped by `nix flake lock --update-input llm-agents`.
    llm-agents = {
      url = "github:numtide/llm-agents.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Freebuff CLI and Desktop are separate, independently-versioned release trains (no flake).
    # Bump: edit the version in the URL, then `nix flake lock --update-input <name>`.
    # check versions with: `git ls-remote --tags https://github.com/CodebuffAI/codebuff-community | grep freebuff | awk '{print $2}' | sort -V`
    freebuff-cli-src = {
      url = "https://github.com/CodebuffAI/codebuff-community/releases/download/freebuff-v0.2.38/freebuff-linux-x64-baseline.tar.gz";
      flake = false;
    };
    freebuff-desktop-src = {
      url = "https://github.com/CodebuffAI/codebuff-community/releases/download/freebuff-desktop-v0.0.206/Freebuff-0.0.206-linux-x86_64.AppImage";
      flake = false;
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      llm-agents,
      freebuff-cli-src,
      freebuff-desktop-src,
    }:
    let
      specialArgs = {
        inherit
          llm-agents
          freebuff-cli-src
          freebuff-desktop-src
          ;
      };
      mkHost =
        name:
        nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          inherit specialArgs;
          modules = [
            ./configuration.nix
            ./hosts/${name}
            { networking.hostName = name; }
          ];
        };
    in
    {
      nixosConfigurations = nixpkgs.lib.genAttrs [ "t530" "t530i" ] mkHost;
    };
}
