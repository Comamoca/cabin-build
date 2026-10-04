{
  description = "C++ package manager and build system";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs?ref=nixpkgs-unstable";
    treefmt-nix.url = "github:numtide/treefmt-nix";
    flake-parts.url = "github:hercules-ci/flake-parts";
    systems.url = "github:nix-systems/default";
    git-hooks-nix.url = "github:cachix/git-hooks.nix";
  };

  outputs =
    inputs@{
      self,
      systems,
      nixpkgs,
      flake-parts,
      ...
    }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        inputs.treefmt-nix.flakeModule
        inputs.git-hooks-nix.flakeModule
      ];
      systems = import inputs.systems;

      perSystem =
        {
          config,
          pkgs,
          system,
          ...
        }:
        let
          generated = import ./_sources/generated.nix;
          sources = generated {
            fetchurl = builtins.fetchurl;
            fetchgit = builtins.fetchgit;
            fetchFromGitHub = pkgs.fetchFromGitHub;
            dockerTools = pkgs.dockerTools;
          };

          cabin = pkgs.rustPlatform.buildRustPackage {
            pname = sources.cabin.pname;
            version = sources.cabin.version;

            src = sources.cabin.src;

            cargoLock.lockFile = "${sources.cabin.src}/Cargo.lock";

            # Integration tests shell out to a C/C++ toolchain and ninja, and
            # some of them reach the network.
            doCheck = false;

            meta = {
              description = "C++ package manager and build system";
              homepage = "https://cabinpkg.com";
              license = pkgs.lib.licenses.asl20;
              mainProgram = "cabin";
            };
          };

          git-secrets' = pkgs.writeShellApplication {
            name = "git-secrets";
            runtimeInputs = [ pkgs.git-secrets ];
            text = ''
              git secrets --scan
            '';
          };
        in
        {
          treefmt = {
            projectRootFile = "flake.nix";
            programs = {
              nixfmt.enable = true;
            };

            settings.formatter = { };
          };

          pre-commit = {
            check.enable = true;
            settings = {
              hooks = {
                treefmt.enable = true;
                ripsecrets.enable = true;
                git-secrets = {
                  enable = true;
                  name = "git-secrets";
                  entry = "${git-secrets'}/bin/git-secrets";
                  language = "system";
                  types = [ "text" ];
                };
              };
            };
          };

          devShells.default = pkgs.mkShell {
            packages = with pkgs; [
              cargo
              rustc
              clippy
              rustfmt

              nil
            ];
          };

          packages.default = cabin;
        };
    };
}
