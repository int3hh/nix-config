{
  description = "Minimal home-manager config";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = {
    nixpkgs,
    home-manager,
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

      modules = [./home.nix];

      extraSpecialArgs = {inherit username homeDirectory; stateVersion = "25.11";};
    };
  };
}
