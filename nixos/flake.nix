{
  nixConfig = {
    extra-substituters = [
      "https://noctalia.cachix.org"
      "https://cache.numtide.com"
    ];
    extra-trusted-public-keys = [
      "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
      "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
    ];
  };

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    # Provides opencode; packages expose a single hard-coded version per
    # commit, bumped by `nix flake lock --update-input llm-agents`.
    # nixpkgs.follows is omitted on purpose: without it llm-agents builds against
    # its own nixpkgs-unstable and its packages download from cache.numtide.com.
    llm-agents.url = "github:numtide/llm-agents.nix";
    # Native Wayland file manager by the Noctalia team (tracks cachix branch for prebuilt binaries).
    luciole.url = "github:noctalia-dev/luciole/cachix";
    umbriel.url = "github:noctalia-dev/umbriel";
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    /* Freebuff CLI and Desktop are separate, independently-versioned release trains (no flake).
       Bump: edit the version in the URL, then `nix flake update <name>`. Check versions with: 
       git ls-remote --tags https://github.com/CodebuffAI/codebuff-community | grep freebuff | awk '{print $2}' | sort -V
    */
    freebuff-cli-src = {
      url = "https://github.com/CodebuffAI/codebuff-community/releases/download/freebuff-v0.2.39/freebuff-linux-x64-baseline.tar.gz";
      flake = false;
    };
    freebuff-desktop-src = {
      url = "https://github.com/CodebuffAI/codebuff-community/releases/download/freebuff-desktop-v0.0.212/Freebuff-0.0.212-linux-x86_64.AppImage";
      flake = false;
    };
  };

  outputs = { self, nixpkgs, ... }@inputs:
    let
      # Forward all flake inputs to NixOS modules without repeating their names.
      specialArgs = removeAttrs inputs [ "self" "nixpkgs" ];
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
      nixosConfigurations = nixpkgs.lib.genAttrs (builtins.attrNames (
        nixpkgs.lib.filterAttrs (_: type: type == "directory") (builtins.readDir ./hosts)
      )) mkHost;
    };
}
