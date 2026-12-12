{
  description = "nhooey's NUR packages (aggregator)";

  # =====================================================================
  # Adding another of your Nix flake repos to this aggregator
  # =====================================================================
  # Add ONE input block below — that's it. Every input that isn't listed in
  # `infrastructureInputs` (in the `outputs` let-binding) is treated as a
  # downstream NUR-style flake. Its `packages.<system>` and
  # `legacyPackages.<system>` outputs are merged into this flake's, so:
  #
  #     nix run github:nhooey/nur-packages#<name>
  #
  # works for any package any of your repos exposes.
  #
  # Example (commented out — uncomment / add when ready):
  #
  #     nix-skills = {
  #       url = "github:nhooey/nix-skills";
  #       inputs.nixpkgs.follows = "nixpkgs";
  #     };
  #
  # Last-write-wins on name collisions; rename the package in its source
  # repo to disambiguate.
  inputs = {
    # nixos-unstable tracks recent toolchains and packages across aggregated repos.
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    # Shared infrastructure inputs declared once at the root so every input
    # below can `follows` them to a single node, collapsing the duplicated
    # nix-systems / flake-parts / treefmt-nix subtrees that otherwise bloat
    # flake.lock. Listed in `infrastructureInputs` below so they are not
    # mistaken for aggregated package repos.
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    systems.url = "github:nix-systems/default";
    crane.url = "github:ipetkov/crane";
    devshell = {
      url = "github:numtide/devshell";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    gradle2nix = {
      url = "github:nhooey/gradle2nix/v2_bugfix-remove-param-console-plain";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Aggregated downstream repositories (alphabetical).
    # `agent-skills-nix` also provides `darwinModules.default` and the devshell
    # skill-reconcile hook. The dev-shell skill set itself lives in the runtime
    # `skills-devshell/` sub-flake, keeping the skill mesh out of this root lock.
    agent-skills-nix = {
      url = "github:nhooey/agent-skills-nix";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
        devshell.follows = "devshell";
      };
    };

    # The single conduit to every skills-* repo this flake aggregates as
    # packages. agent-skills-nixpkgs aggregates nhooey/{nix-gstack, git-skills,
    # nix-skills} and the third-party skill wrappers under
    # `agent-skills-nixpkgs/pkgs/`, so we rely on it to forward those packages
    # (merged into this flake's `packages.<system>`) instead of importing each
    # repo as a direct input here. This stays a root input because it feeds a
    # NON-dev-shell output (the aggregated package set), unlike the
    # dev-shell-only skill sources now isolated in `skills-devshell/`.
    agent-skills-nixpkgs = {
      url = "github:nhooey/agent-skills-nixpkgs";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
        devshell.follows = "devshell";
        # Follow agent-skills-nixpkgs's builder lib onto the root's so the two
        # share one agent-skills-nix node instead of locking a second builder
        # subtree.
        agent-skills-nix.follows = "agent-skills-nix";
        # Deduplicate transitive skill-repo inputs onto agent-skills-nixpkgs's
        # own pins so a skill release moves a single input in flake.lock.
        coding-agent-skills.inputs.document-skills.follows = "agent-skills-nixpkgs/document-skills";
        git-skills.inputs = {
          document-skills.follows = "agent-skills-nixpkgs/document-skills";
          agent-plugins-nix.inputs.agent-skills-nix.follows = "agent-skills-nix";
          git-marshal.follows = "git-marshal";
          git-worktree-manager.follows = "git-worktree-manager";
        };
        macos-skills.inputs.document-skills.follows = "agent-skills-nixpkgs/document-skills";
        nix-skills.inputs.document-skills.follows = "agent-skills-nixpkgs/document-skills";
        python-skills.inputs.document-skills.follows = "agent-skills-nixpkgs/document-skills";
        shell-skills.inputs = {
          document-skills.follows = "agent-skills-nixpkgs/document-skills";
          skill-authoring-skills.follows = "agent-skills-nixpkgs/skill-authoring-skills";
        };
        software-design-skills.inputs.document-skills.follows = "agent-skills-nixpkgs/document-skills";
        typescript-skills.inputs.document-skills.follows = "agent-skills-nixpkgs/document-skills";
        writing-skills.inputs.document-skills.follows = "agent-skills-nixpkgs/document-skills";
        xtdb-skills.inputs = {
          document-skills.follows = "agent-skills-nixpkgs/document-skills";
          skill-authoring-skills.follows = "agent-skills-nixpkgs/skill-authoring-skills";
        };
      };
    };

    cljfmt = {
      url = "github:nhooey/nix-cljfmt";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    declarative-plans = {
      url = "github:nhooey/declarative-plans";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
      };
    };

    git-marshal = {
      url = "github:nhooey/git-marshal";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
        crane.follows = "crane";
      };
    };

    git-worktree-manager = {
      url = "github:nhooey/git-worktree-manager";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
        treefmt-nix.follows = "treefmt-nix";
        agent-skills-nix.follows = "agent-skills-nix";
        crane.follows = "crane";
      };
    };

    jellyfin-settings = {
      url = "github:nhooey/jellyfin-settings";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
        treefmt-nix.follows = "treefmt-nix";
        agent-skills-nix.follows = "agent-skills-nix";
      };
    };

    nix-devshell-cached-exports = {
      url = "github:nhooey/nix-devshell-cached-exports";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
        treefmt-nix.follows = "treefmt-nix";
        agent-skills-nix.follows = "agent-skills-nix";
      };
    };

    nix-flake-bump-cascade = {
      url = "github:nhooey/nix-flake-bump-cascade";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
        treefmt-nix.follows = "treefmt-nix";
        agent-skills-nix.follows = "agent-skills-nix";
        crane.follows = "crane";
      };
    };

    nix-jetbrains-project-setup = {
      url = "github:nhooey/nix-jetbrains-project-setup";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
        treefmt-nix.follows = "treefmt-nix";
      };
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      flake-parts,
      systems,
      devshell,
      gradle2nix,
      treefmt-nix,
      agent-skills-nix,
      ...
    }@inputs:
    let
      inherit (nixpkgs) lib;

      # Inputs that power this flake itself, not downstream package repos.
      # Everything else in `inputs` is treated as an aggregated repo.
      # `devshell` hosts the dev shell. `agent-skills-nix`, the builder
      # library behind the `darwinModules` hook and the dev shell's
      # `devshellSkillsHook` wiring, is aggregated too, for its `agy`
      # package. The dev-shell skill sources live in the runtime
      # `skills-devshell/` sub-flake, not here.
      infrastructureInputs = [
        "self"
        "nixpkgs"
        "flake-parts"
        "systems"
        "crane"
        "devshell"
        "gradle2nix"
        "treefmt-nix"
      ];

      aggregatedInputs = builtins.removeAttrs inputs infrastructureInputs;

      # Every aggregated input's `field` for `system`, merged, with the
      # `default` alias each flake exports stripped (or promoted to the
      # input's name when it is the only one); see lib/aggregated-for.nix.
      aggregatedFor = import ./lib/aggregated-for.nix {
        inherit lib;
        metaKeys = [ "default" ];
      } aggregatedInputs;

      # Root-side wiring for the runtime `skills-devshell/` sub-flake. The skill
      # set itself is defined in `skills-devshell/flake.nix` and invoked via
      # `nix run "$PRJ_ROOT/skills-devshell#..."` at runtime, so the skill
      # sources stay out of this root's lock.
      devshellSkills = agent-skills-nix.lib.devshellSkillsHook { };
    in
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        devshell.flakeModule
        treefmt-nix.flakeModule
      ];

      # Restrict to systems gradle2nix actually has a builder for; otherwise
      # evaluating `legacyPackages.${system}` on an unsupported host errors.
      systems = lib.filter (s: gradle2nix.builders ? ${s}) (import systems);

      flake = {
        lib.mkComposableCliWrapper =
          pkgs: pkgs.callPackage ./pkgs/composable-cli-wrapper/mk-composable-cli-wrapper.nix { };

        # Home Manager modules re-exported from aggregated repos, so a
        # consumer of this flake needs no extra input to use them:
        #     imports = [ inputs.nur-packages.homeModules.nix-jetbrains-project-setup ];
        homeModules = {
          nix-jetbrains-project-setup = inputs.nix-jetbrains-project-setup.homeModules.default;
          jellyfin-settings = inputs.jellyfin-settings.homeModules.default;
        };

        darwinModules = {
          # Drop-in nix-darwin module: wires agent-skills-nix's user-activation
          # hook so `darwin-rebuild switch` reconciles `~/.claude/skills/<name>` for
          # every skill the consumer puts in `environment.systemPackages`.
          default =
            { lib, ... }:
            {
              imports = [ agent-skills-nix.darwinModules.default ];
              services.agent-skills-nix = {
                enable = lib.mkDefault true;
                scope = lib.mkDefault "personal";
              };
            };

          # services.background-items: keeps the launchd jobs it lists on, off or
          # absent (and nothing else), keeps a list of apps open at login, and
          # names nix-darwin's own jobs in System Settings' Login Items list.
          background-items = ./modules/background-items;

          # Schedules `nix-devshell-cached-exports --prune` from a launchd user agent.
          nix-devshell-cached-exports = inputs.nix-devshell-cached-exports.darwinModules.default;
        };
      };

      perSystem =
        {
          pkgs,
          self',
          system,
          ...
        }:
        let
          localAttrs = import ./default.nix {
            inherit pkgs;
            buildGradlePackage = gradle2nix.builders.${system}.buildGradlePackage;
          };

          # `nur-packages`, the dev shell's command for listing and building
          # this flake's packages; see tools/nur-packages.
          nurPackagesTool = pkgs.callPackage ./tools/nur-packages/package.nix { };

          # `background-items`, the command behind darwinModules.background-items,
          # exposed on Darwin so `nix run .#background-items -- --check` works
          # without the module.
          backgroundItemsPackage = lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
            background-items = pkgs.callPackage ./modules/background-items/package.nix { };
          };

          composableWrappers = pkgs.callPackage ./pkgs/composable-cli-wrapper { };
        in
        {
          treefmt = {
            projectRootFile = "flake.nix";
            programs = {
              nixfmt.enable = true;
              shfmt = {
                enable = true;
                indent_size = 2;
              };
            };
            settings = {
              formatter.shfmt.includes = [
                "tests/background-items/stubs/*"
                "tests/composable-cli-wrapper/stubs/*"
                "tests/nur-packages/stubs/*"
              ];
              global.excludes = [
                ".agents/**"
                ".claude/**"
                "*.bats"
              ];
            };
          };

          legacyPackages = localAttrs // aggregatedFor "legacyPackages" system;

          packages =
            lib.filterAttrs (_: lib.isDerivation) localAttrs
            // aggregatedFor "packages" system
            // backgroundItemsPackage
            // {
              inherit (composableWrappers)
                agy
                agy-unwrapped
                claude
                claude-unwrapped
                codex
                codex-unwrapped
                opencode
                opencode-unwrapped
                ;
            };

          devshells.default = {
            name = "nur-packages";
            motd = ''
              {bold}{14}🚀 Entering nur-packages dev shell{reset}
              Run {bold}menu{reset} to list available commands.
            '';
            devshell.startup.install-skills.text = devshellSkills.startup;
            commands = [
              {
                category = "dev";
                package = nurPackagesTool;
                help = "List (`list`) and build (`build <package>...`) this flake's packages";
              }
            ]
            ++ devshellSkills.standardCommands
            ++ devshellSkills.commands;
          };

          checks = {
            aggregated-for = import ./tests/aggregated-for { inherit pkgs; };

            readme-inputs-sync = import ./tests/readme-inputs-sync {
              inherit pkgs;
              readmePath = ./README.md;
              expectedInputs = builtins.attrNames aggregatedInputs;
            };

            nur-packages-shellcheck =
              pkgs.runCommand "nur-packages-shellcheck" { nativeBuildInputs = [ pkgs.shellcheck ]; }
                ''
                  cd ${./.}
                  shellcheck tools/nur-packages/nur-packages.sh tests/nur-packages/stubs/*
                  touch $out
                '';

            # The command, built, against a stub of nix.
            nur-packages-unit =
              pkgs.runCommand "nur-packages-unit"
                {
                  nativeBuildInputs = [
                    pkgs.bash
                    pkgs.bats
                    pkgs.coreutils
                    pkgs.gnugrep
                    pkgs.gnused
                  ];
                }
                ''
                  cp -r ${./.} src
                  chmod -R u+w src
                  cd src
                  patchShebangs tests/nur-packages
                  NP_SCRIPT=${lib.getExe nurPackagesTool} bats tests/nur-packages/unit.bats
                  touch $out
                '';

            composable-cli-wrapper-shellcheck =
              pkgs.runCommand "composable-cli-wrapper-shellcheck" { nativeBuildInputs = [ pkgs.shellcheck ]; }
                ''
                  cd ${./.}
                  shellcheck pkgs/composable-cli-wrapper/scripts/*.sh tests/composable-cli-wrapper/stubs/*
                  touch $out
                '';

            composable-cli-wrapper-unit =
              pkgs.runCommand "composable-cli-wrapper-unit"
                {
                  nativeBuildInputs = [
                    pkgs.bash
                    pkgs.bats
                    pkgs.coreutils
                    pkgs.git
                    pkgs.gnugrep
                    pkgs.gnused
                    pkgs.jq
                  ];
                }
                ''
                  cp -r ${./.} src
                  chmod -R u+w src
                  cd src
                  patchShebangs pkgs/composable-cli-wrapper/scripts tests/composable-cli-wrapper
                  AGY_PKG=${self'.packages.agy} \
                  CLAUDE_PKG=${self'.packages.claude} \
                  CODEX_PKG=${self'.packages.codex} \
                  OPENCODE_PKG=${self'.packages.opencode} \
                    bats tests/composable-cli-wrapper/unit.bats
                  touch $out
                '';
          }
          // lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
            background-items = self'.packages.background-items;

            background-items-shellcheck =
              pkgs.runCommand "background-items-shellcheck" { nativeBuildInputs = [ pkgs.shellcheck ]; }
                ''
                  cd ${./.}
                  shellcheck modules/background-items/*.sh tests/background-items/stubs/*
                  touch $out
                '';

            # The command, built, against stubs of launchctl, osascript, sudo
            # and sfltool, in a temporary HOME and root folder.
            background-items-unit =
              pkgs.runCommand "background-items-unit"
                {
                  nativeBuildInputs = [
                    pkgs.bash
                    pkgs.bats
                    pkgs.coreutils
                    pkgs.jq
                  ];
                }
                ''
                  cp -r ${./.} src
                  chmod -R u+w src
                  cd src
                  patchShebangs tests/background-items
                  export HOME=$TMPDIR/home
                  mkdir -p "$HOME"
                  BI_SCRIPT=${lib.getExe self'.packages.background-items} bats tests/background-items/unit.bats
                  touch $out
                '';

            # The module evaluated against stubs of the nix-darwin options it
            # reads and sets; see tests/background-items/darwin-module.nix.
            background-items-darwin-module = import ./tests/background-items/darwin-module.nix {
              inherit pkgs;
            };
          };
        };
    };
}
