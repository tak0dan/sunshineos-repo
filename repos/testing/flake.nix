{
  description = "sunshine-testing: ALPHA packages of the Sunshine repository family (Blood and CursedC ports, experiments)";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  outputs = { self, nixpkgs }: {
    overlays.default = import ./overlay.nix;
    packages.x86_64-linux = { };
  };
}
