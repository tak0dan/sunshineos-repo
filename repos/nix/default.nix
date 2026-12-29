# Channel (non-flake) use, as Eirwen does:  nixpkgs.overlays = [ (import /path/to/sunshine-nix/overlay.nix) ];
{ pkgs ? import <nixpkgs> { overlays = [ (import ./overlay.nix) ]; } }: { inherit (pkgs) sunshine-tools-nixos; }
