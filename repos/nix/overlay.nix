final: prev: {
  sunshine-tools-nixos = import ./pkgs/sunshine-tools-nixos.nix { inherit (final) callPackage; };
}
