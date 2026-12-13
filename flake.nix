{
  description = "Helium's official AppImage, packaged for Nix";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
    in
    {
      packages.${system} = {
        helium = pkgs.callPackage ./package.nix { };
        default = self.packages.${system}.helium;
      };

      apps.${system}.default = {
        type = "app";
        program = nixpkgs.lib.getExe self.packages.${system}.helium;
      };

      # Adds `pkgs.helium`.
      overlays.default = final: _prev: { helium = final.callPackage ./package.nix { }; };

      nixosModules.default = {
        nixpkgs.overlays = [ self.overlays.default ];
      };

      # See tests/vm.nix. Needs KVM.
      checks.${system}.vm = import ./tests/vm.nix {
        inherit pkgs;
        inherit (self.packages.${system}) helium;
      };
    };
}
