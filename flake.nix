{
  description = "Unreal Tournament 2004";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    flake-parts.url = "github:hercules-ci/flake-parts";
  };

  outputs = inputs@{ flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [ "x86_64-linux" ];

      perSystem = { system, ... }:
        let
          pkgs = import inputs.nixpkgs { inherit system; config.allowUnfree = true; };
        in {
        packages = {
          default = pkgs.callPackage ./pkgs/ut2004 { };
          server = pkgs.callPackage ./pkgs/ut2004 { serverOnly = true; };
        };
      };
    };
}
