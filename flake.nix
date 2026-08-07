{
  description = "Minimal home-manager config";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    kimi-code = {
      url = "github:noosxe/kimi-code";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixvim = {
      url = "github:nix-community/nixvim";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = {
    nixpkgs,
    home-manager,
    kimi-code,
    nixvim,
    ...
  }: let
    system = "x86_64-linux";
    pkgs = import nixpkgs {inherit system;};

    username = builtins.getEnv "USER";
    homeDirectory = builtins.getEnv "HOME";
  in {
    formatter.${system} = pkgs.alejandra;

    homeConfigurations.${username} = home-manager.lib.homeManagerConfiguration {
      inherit pkgs;

      modules = [nixvim.homeModules.nixvim ./home.nix];

      extraSpecialArgs = {inherit username homeDirectory kimi-code; stateVersion = "25.11";};
    };
  };
}
