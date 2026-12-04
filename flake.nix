{
  description = "Unreal Tournament 2004";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    flake-parts.url = "github:hercules-ci/flake-parts";
  };

  outputs = inputs@{ flake-parts, self, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [ "x86_64-linux" ];

      flake.nixosModules.ute2004-dedicated = import ./modules/ute2004-dedicated self;

      perSystem = { system, ... }:
        let
          pkgs = import inputs.nixpkgs { inherit system; config.allowUnfree = true; };
        in {
        packages = {
          default = pkgs.callPackage ./pkgs/ut2004 { };
          server = pkgs.callPackage ./pkgs/ut2004 { serverOnly = true; };
        };

        checks.nixos-module = pkgs.testers.runNixOSTest (import ./modules/ute2004-dedicated/test.nix self);
      };
    };
}
