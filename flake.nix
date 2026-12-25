{
  description = "Personal website — Zola + katex-rs pre-build";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = import nixpkgs { inherit system; };
      in
      {
        devShells.default = pkgs.mkShell {
          packages = with pkgs; [
            zola
            rustc
            cargo
            clippy
            watchexec
            markdownlint-cli2
            librsvg     # make favicons: rasterise static/favicon.svg
            imagemagick # make favicons: pack the .ico
          ];
        };
      });
}
