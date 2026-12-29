{
  description = "sunshine-nix: the SunshineOS-specific tools for NixOS bases (Eirwen)";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; overlays = [ self.overlays.default ]; };
    in {
      overlays.default = import ./overlay.nix;
      packages.${system} = { inherit (pkgs) sunshine-tools-nixos; default = pkgs.sunshine-tools-nixos; };
    };
}
