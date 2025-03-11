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
          stdenv = pkgs.stdenv;

          generated = import ./_sources/generated.nix;
          sources = generated {
            fetchurl = builtins.fetchurl;
            fetchgit = builtins.fetchgit;
            fetchFromGitHub = pkgs.fetchFromGitHub;
            dockerTools = pkgs.dockerTools;
          };

          makefile = pkgs.writeText "Makefile" ''
            CXX ?= clang++
            CABIN_TIDY ?= clang-tidy
            PREFIX ?= /usr/local
            INSTALL ?= install
            COMMIT_HASH ?= $(shell git rev-parse HEAD)
            COMMIT_SHORT_HASH ?= $(shell git rev-parse --short=8 HEAD)
            COMMIT_DATE ?= $(shell git show -s --date=format-local:'%Y-%m-%d' --format=%cd)
            
            DEBUG_FLAGS := -g -O0 -DDEBUG
            RELEASE_FLAGS := -O3 -DNDEBUG -flto
            CXXFLAGS := -std=c++$(shell grep -m1 edition cabin.toml | cut -f 2 -d'"')
            CXXFLAGS += -fdiagnostics-color 
            CXXFLAGS += $(shell grep cxxflags cabin.toml | sed 's/cxxflags = \[//; s/\]//; s/"//g' | tr ',' ' ')
            ifeq ($(RELEASE), 1)
            	CXXFLAGS += $(RELEASE_FLAGS)
            else
            	CXXFLAGS += $(DEBUG_FLAGS)
            endif
            
            O := build
            PROJECT := $(O)/cabin
            VERSION := $(shell grep -m1 version cabin.toml | cut -f 2 -d'"')
            MKDIR_P := @mkdir -p
            
            LIBGIT2_VERREQ := libgit2 >= 1.7.0, libgit2 < 1.10.0
            LIBCURL_VERREQ := libcurl >= 7.79.1, libcurl < 9.0.0
            NLOHMANN_JSON_VERREQ := nlohmann_json >= 3.10.5, nlohmann_json < 4.0.0
            TBB_VERREQ := tbb >= 2021.5.0, tbb < 2023.0.0
            FMT_VERREQ := fmt >= 9.0.0, fmt < 12.0.0
            SPDLOG_VERREQ := spdlog >= 1.8.0, spdlog < 2.0.0
            TOML11_VER := $(shell grep -m1 toml11 cabin.toml | sed 's/.*tag = \(.*\)}/\1/' | tr -d '"')
            RESULT_VER := $(shell grep -m1 cpp-result cabin.toml | sed 's/.*tag = \(.*\)}/\1/' | tr -d '"')
            
            DEFINES := -DCABIN_CABIN_PKG_VERSION='"$(VERSION)"' \
              -DCABIN_CABIN_COMMIT_HASH='"$(COMMIT_HASH)"' \
              -DCABIN_CABIN_COMMIT_SHORT_HASH='"$(COMMIT_SHORT_HASH)"' \
              -DCABIN_CABIN_COMMIT_DATE='"$(COMMIT_DATE)"'
            INCLUDES := -Isrc -isystem $(O)/DEPS/toml11/include \
              -isystem $(O)/DEPS/mitama-cpp-result/include \
              $(shell pkg-config --cflags '$(LIBGIT2_VERREQ)') \
              $(shell pkg-config --cflags '$(LIBCURL_VERREQ)') \
              $(shell pkg-config --cflags '$(NLOHMANN_JSON_VERREQ)') \
              $(shell pkg-config --cflags '$(TBB_VERREQ)') \
              $(shell pkg-config --cflags '$(FMT_VERREQ)') \
              $(shell pkg-config --cflags '$(SPDLOG_VERREQ)')
            LIBS := $(shell pkg-config --libs '$(LIBGIT2_VERREQ)') \
              $(shell pkg-config --libs '$(LIBCURL_VERREQ)') \
              $(shell pkg-config --libs '$(TBB_VERREQ)') \
              $(shell pkg-config --libs '$(FMT_VERREQ)') \
              $(shell pkg-config --libs '$(SPDLOG_VERREQ)')
            
            SRCS := $(shell find src -name '*.cc')
            OBJS := $(patsubst src/%,$(O)/%,$(SRCS:.cc=.o))
            DEPS := $(OBJS:.o=.d)
            
            UNITTEST_SRCS := src/BuildConfig.cc src/Algos.cc src/Semver.cc src/VersionReq.cc src/Manifest.cc src/Cli.cc src/Builder/Project.cc
            UNITTEST_OBJS := $(patsubst src/%,$(O)/tests/test_%,$(UNITTEST_SRCS:.cc=.o))
            UNITTEST_BINS := $(UNITTEST_OBJS:.o=)
            UNITTEST_DEPS := $(UNITTEST_OBJS:.o=.d)
            
            TIDY_TARGETS := $(patsubst src/%,tidy_%,$(SRCS))
            
            .PHONY: all test $(TIDY_TARGETS)
            
            all: check_deps $(PROJECT)
            
            check_deps:
            	@pkg-config '$(LIBGIT2_VERREQ)' || (echo "Error: $(LIBGIT2_VERREQ) not found" && exit 1)
            	@pkg-config '$(LIBCURL_VERREQ)' || (echo "Error: $(LIBCURL_VERREQ) not found" && exit 1)
            	@pkg-config '$(NLOHMANN_JSON_VERREQ)' || (echo "Error: $(NLOHMANN_JSON_VERREQ) not found" && exit 1)
            	@pkg-config '$(TBB_VERREQ)' || (echo "Error: $(TBB_VERREQ) not found" && exit 1)
            	@pkg-config '$(FMT_VERREQ)' || (echo "Error: $(FMT_VERREQ) not found" && exit 1)
            	@pkg-config '$(SPDLOG_VERREQ)' || (echo "Error: $(SPDLOG_VERREQ) not found" && exit 1)
            
            $(PROJECT): $(OBJS)
            	$(CXX) $(CXXFLAGS) $^ $(LIBS) $(LDFLAGS) -o $@
            
            $(O)/%.o: src/%.cc 
            	$(MKDIR_P) $(@D)
            	$(CXX) $(CXXFLAGS) -MMD $(DEFINES) $(INCLUDES) -c $< -o $@
            
            -include $(DEPS)
            
            
            test: $(UNITTEST_BINS)
            	@$(O)/tests/test_BuildConfig
            	@$(O)/tests/test_Algos
            	@$(O)/tests/test_Semver
            	@$(O)/tests/test_VersionReq
            	@$(O)/tests/test_Manifest
            	@$(O)/tests/test_Cli
            	@$(O)/tests/test_Builder/Project
            
            $(O)/tests/test_%.o: src/%.cc $(GIT_DEPS)
            	$(MKDIR_P) $(@D)
            	$(CXX) $(CXXFLAGS) -MMD -DCABIN_TEST $(DEFINES) $(INCLUDES) -c $< -o $@
            
            -include $(UNITTEST_DEPS)
            
            $(O)/tests/test_BuildConfig: $(O)/tests/test_BuildConfig.o $(O)/Algos.o \
              $(O)/TermColor.o $(O)/Manifest.o $(O)/Parallelism.o $(O)/Semver.o \
              $(O)/VersionReq.o $(O)/Git2/Repository.o $(O)/Git2/Object.o $(O)/Git2/Oid.o \
              $(O)/Git2/Global.o $(O)/Git2/Config.o $(O)/Git2/Exception.o $(O)/Git2/Time.o \
              $(O)/Git2/Commit.o $(O)/Command.o $(O)/Dependency.o $(O)/Builder/Compiler.o \
              $(O)/Builder/Project.o
            	$(CXX) $(CXXFLAGS) $^ $(LIBS) $(LDFLAGS) -o $@
            
            $(O)/tests/test_Algos: $(O)/tests/test_Algos.o $(O)/TermColor.o $(O)/Command.o
            	$(CXX) $(CXXFLAGS) $^ $(LIBS) $(LDFLAGS) -o $@
            
            $(O)/tests/test_Semver: $(O)/tests/test_Semver.o $(O)/TermColor.o
            	$(CXX) $(CXXFLAGS) $^ $(LIBS) $(LDFLAGS) -o $@
            
            $(O)/tests/test_VersionReq: $(O)/tests/test_VersionReq.o $(O)/TermColor.o \
              $(O)/Semver.o
            	$(CXX) $(CXXFLAGS) $^ $(LIBS) $(LDFLAGS) -o $@
            
            $(O)/tests/test_Manifest: $(O)/tests/test_Manifest.o $(O)/TermColor.o \
              $(O)/Semver.o $(O)/VersionReq.o $(O)/Algos.o $(O)/Git2/Repository.o \
              $(O)/Git2/Global.o $(O)/Git2/Oid.o $(O)/Git2/Config.o $(O)/Git2/Exception.o \
              $(O)/Git2/Object.o $(O)/Command.o $(O)/Dependency.o $(O)/Builder/Compiler.o
            	$(CXX) $(CXXFLAGS) $^ $(LIBS) $(LDFLAGS) -o $@
            
            $(O)/tests/test_Cli: $(O)/tests/test_Cli.o $(O)/Algos.o $(O)/TermColor.o \
              $(O)/Command.o
            	$(CXX) $(CXXFLAGS) $^ $(LIBS) $(LDFLAGS) -o $@
            
            $(O)/tests/test_Builder/Project: $(O)/tests/test_Builder/Project.o $(O)/Algos.o \
              $(O)/Command.o $(O)/Builder/Compiler.o $(O)/TermColor.o $(O)/Manifest.o $(O)/Semver.o \
              $(O)/VersionReq.o $(O)/Dependency.o $(O)/Git2/Repository.o $(O)/Git2/Global.o \
              $(O)/Git2/Oid.o $(O)/Git2/Time.o $(O)/Git2/Commit.o $(O)/Git2/Object.o \
              $(O)/Git2/Config.o $(O)/Git2/Exception.o
            	$(CXX) $(CXXFLAGS) $^ $(LIBS) $(LDFLAGS) -o $@
            
            
            tidy: $(TIDY_TARGETS)
            
            $(TIDY_TARGETS): tidy_%: src/% $(GIT_DEPS)
            	$(CABIN_TIDY) $(CABIN_TIDY_FLAGS) $< -- $(CXXFLAGS) $(DEFINES) -DCABIN_TEST $(INCLUDES)
          ''; 

          toml11 = stdenv.mkDerivation {
            pname = "cabin";
            version = "v4.2.0";

            nativeBuildInputs = [ pkgs.cmake ];

            src = pkgs.fetchFromGitHub {
              owner = "ToruNiina";
              repo = "toml11";
              rev = "v4.4.0";
              hash = "sha256-sgWKYxNT22nw376ttGsTdg0AMzOwp8QH3E8mx0BZJTQ=";
            };
          };

          mitama-cpp-result = stdenv.mkDerivation {
            pname = "mitama-cpp-result";
            version = "v10.0.0";

            nativeBuildInputs = [ pkgs.cmake ];

            src = pkgs.fetchFromGitHub {
              owner = "loliGothicK";
              repo = "mitama-cpp-result";
              rev = "v11.0.0";
              hash = "sha256-YqC19AarJgz5CagNI1wyHGJ3xoUeeufDDbjFvQwDOjo=";
            };
          };

          cabin = stdenv.mkDerivation rec {
            pname = "cabin";
            version = "0.0.1";

            src = sources.cabin.src;
            # src = ./.;
            # src = pkgs.fetchFromGitHub {
            #   owner = "cabinpkg";
            #   repo = "cabin";
            #   rev = "main";
            #   hash = "sha256-ONHgHAx0RytNNMc6pw2aM+z/RXCs7UwUKLo0jPMBJ20=";
            # };

            postPatch = ''
              cp ${makefile} Makefile
            '';

            nativeBuildInputs = with pkgs; [
              pkg-config
              libgcc
            ];

            buildInputs = with pkgs; [
              fmt
              libgit2
              curl
              tbb_2022_0
              nlohmann_json
              spdlog
              libgcc

              toml11
              mitama-cpp-result
            ];

            preCheckPhase = ''
              make check_deps
            '';

            preBuildPhases = [
              "preCheckPhase"
            ];

            installPhase = ''
              mkdir -p $out/bin

              cp ./build/${pname} $out/bin/${pname}
            '';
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
              fmt
              libgit2
              curl
              tbb_2022_0
              nlohmann_json
              spdlog

              toml11
              mitama-cpp-result

              pkg-config
              
              nil
            ];
          };

          packages.default = cabin;
        };
    };
}
