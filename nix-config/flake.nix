{
  description = "NixOS configuration";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

    # `follows` makes every input build against the nixpkgs above instead of
    # fetching its own, which is the whole point of moving off fetchTarball.
    disko = {
      url = "github:nix-community/disko/v1.13.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixvim = {
      url = "github:nix-community/nixvim/nixos-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    littlesnitch = {
      url = "github:noblepayne/littlesnitch-linux-flake/d337d3f5b6f992bc70a273011ed1d8ba4c256580";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    microvm = {
      url = "github:microvm-nix/microvm.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { nixpkgs, disko, ... }@inputs:
    {
      nixosConfigurations.nixos = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        specialArgs = { inherit inputs; };
        modules = [ ./configuration.nix ];
      };

      # So install.sh partitions with the same disko the config is pinned to,
      # rather than whatever `nix run github:...` resolves to that day.
      packages.x86_64-linux.disko = disko.packages.x86_64-linux.disko;

      # `nix fmt` from anywhere in the tree. Plain nixfmt: since 25.05 it is
      # nixfmt-rfc-style by default, which is the layout the existing
      # modules are already written in.
      formatter.x86_64-linux = nixpkgs.legacyPackages.x86_64-linux.nixfmt;
    };
}
