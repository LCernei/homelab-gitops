{
  description = "Homelab: NixOS configuration for the containers VM";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Private companion repo: network.json (plaintext, not public) and SOPS-encrypted secrets.
    # The lock pins it by URL + rev only. Test local edits before pushing with
    # `--override-input secrets path:../homelab-secrets`.
    secrets = {
      url = "git+ssh://git@github.com/LCernei/homelab-secrets.git";
      flake = false;
    };
  };

  outputs =
    {
      nixpkgs,
      disko,
      sops-nix,
      secrets,
      ...
    }:
    {
      nixosConfigurations.containers = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        specialArgs = {
          inherit secrets;
          network = builtins.fromJSON (builtins.readFile "${secrets}/network.json");
        };
        modules = [
          disko.nixosModules.disko
          sops-nix.nixosModules.sops
          ./nixos/hosts/containers/configuration.nix
        ];
      };

      formatter.x86_64-linux = nixpkgs.legacyPackages.x86_64-linux.nixfmt;
    };
}
