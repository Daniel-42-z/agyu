{
  description = "agyu - Antigravity usage table formatter";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
  };

  outputs =
    { self, nixpkgs }:
    let
      supportedSystems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];
      forAllSystems =
        f:
        nixpkgs.lib.genAttrs supportedSystems (
          system:
          f {
            inherit system;
            pkgs = nixpkgs.legacyPackages.${system};
          }
        );
      mkAgyu =
        pkgs:
        pkgs.haskell.packages.ghc910.callCabal2nix "agyu" self { };
    in
    {
      packages = forAllSystems (
        { pkgs, ... }:
        let
          agyu = mkAgyu pkgs;
        in
        {
          default = agyu;
          agyu = agyu;
        }
      );

      apps = forAllSystems (
        { system, ... }:
        {
          default = {
            type = "app";
            program = "${self.packages.${system}.default}/bin/agyu";
          };
          agyu = {
            type = "app";
            program = "${self.packages.${system}.agyu}/bin/agyu";
          };
        }
      );

      overlays.default = final: _prev: {
        agyu = self.packages.${final.stdenv.hostPlatform.system}.agyu;
      };

      devShells = forAllSystems (
        { pkgs, ... }:
        let
          hpkgs = pkgs.haskell.packages.ghc910.extend (
            _hfinal: _hprev: {
              agyu = mkAgyu pkgs;
            }
          );
        in
        {
          default = hpkgs.shellFor {
            packages = p: [ p.agyu ];
            nativeBuildInputs = with hpkgs; [
              cabal-install
              haskell-language-server
            ];
          };
        }
      );
    };
}
