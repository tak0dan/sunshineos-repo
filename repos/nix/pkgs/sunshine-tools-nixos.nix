# Same pin as nixos/eirwen/configuration.nix of SunshineOS: the upstream repository carries its own nix/package.nix.
{ callPackage }:
callPackage ((builtins.fetchTarball {
  url = "https://github.com/tak0dan/sunshine-tools-nixos/archive/refs/tags/v0.1.1.tar.gz";
  sha256 = "0127zj9j1zi80kqjv4h9vnnd82laywvvpfarxawjg9ylsg7m0v6s";
}) + "/nix/package.nix") { }
