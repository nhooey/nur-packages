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
    # below can `follows` them to a single node, collapsing duplicated
    # nix-systems / flake-parts subtrees that otherwise bloat flake.lock.
    # Listed in `infrastructureInputs` below so they are not mistaken for
    # aggregated package repos.
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    systems.url = "github:nix-systems/default";

    # Aggregated downstream repositories (alphabetical).
    # `agent-skills-nix` also provides `darwinModules.default`.
    agent-skills-nix = {
      url = "github:nhooey/agent-skills-nix";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
      };
    };

    # The single conduit to every skills-* repo this flake aggregates as
    # packages. agent-skills-nixpkgs aggregates nhooey/{nix-gstack, git-skills,
    # nix-skills} and the third-party skill wrappers under
    # `agent-skills-nixpkgs/pkgs/`, so we rely on it to forward those packages
    # (merged into this flake's `packages.<system>`) instead of importing each
    # repo as a direct input here.
    agent-skills-nixpkgs = {
      url = "github:nhooey/agent-skills-nixpkgs";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
        # Follow agent-skills-nixpkgs's builder lib onto the root's so the two
        # share one agent-skills-nix node instead of locking a second builder
        # subtree.
        agent-skills-nix.follows = "agent-skills-nix";
        # Deduplicate transitive skill-repo, devshell, and formatter inputs onto
        # shared pins so each collapses to one node.
        coding-agent-skills.inputs = {
          crane.follows = "git-marshal/crane";
          devshell.follows = "agent-skills-nix/devshell";
          treefmt-nix.follows = "agent-skills-nixpkgs/document-skills/treefmt-nix";
          document-skills.follows = "agent-skills-nixpkgs/document-skills";
          agent-plugins-nix.inputs = {
            nixpkgs.follows = "nixpkgs";
            systems.follows = "systems";
            flake-parts.follows = "flake-parts";
          };
        };
        data-skills.inputs = {
          devshell.follows = "agent-skills-nix/devshell";
          treefmt-nix.follows = "agent-skills-nixpkgs/document-skills/treefmt-nix";
        };
        document-skills.inputs.devshell.follows = "agent-skills-nix/devshell";
        git-skills.inputs = {
          devshell.follows = "agent-skills-nix/devshell";
          treefmt-nix.follows = "agent-skills-nixpkgs/document-skills/treefmt-nix";
          document-skills.follows = "agent-skills-nixpkgs/document-skills";
          agent-plugins-nix.follows = "agent-skills-nixpkgs/coding-agent-skills/agent-plugins-nix";
          git-marshal.follows = "git-marshal";
          git-worktree-manager.follows = "git-worktree-manager";
        };
        macos-skills.inputs = {
          devshell.follows = "agent-skills-nix/devshell";
          treefmt-nix.follows = "agent-skills-nixpkgs/document-skills/treefmt-nix";
          document-skills.follows = "agent-skills-nixpkgs/document-skills";
        };
        nix-gstack.inputs = {
          devshell.follows = "agent-skills-nix/devshell";
          treefmt-nix.follows = "agent-skills-nixpkgs/document-skills/treefmt-nix";
        };
        nix-microsoft-skills.inputs = {
          devshell.follows = "agent-skills-nix/devshell";
          treefmt-nix.follows = "agent-skills-nixpkgs/document-skills/treefmt-nix";
        };
        python-skills.inputs = {
          devshell.follows = "agent-skills-nix/devshell";
          treefmt-nix.follows = "agent-skills-nixpkgs/document-skills/treefmt-nix";
          document-skills.follows = "agent-skills-nixpkgs/document-skills";
        };
        rust-skills.inputs = {
          devshell.follows = "agent-skills-nix/devshell";
          treefmt-nix.follows = "agent-skills-nixpkgs/document-skills/treefmt-nix";
        };
        shell-skills.inputs = {
          devshell.follows = "agent-skills-nix/devshell";
          treefmt-nix.follows = "agent-skills-nixpkgs/document-skills/treefmt-nix";
          document-skills.follows = "agent-skills-nixpkgs/document-skills";
          skill-authoring-skills.follows = "agent-skills-nixpkgs/skill-authoring-skills";
        };
        software-design-skills.inputs = {
          devshell.follows = "agent-skills-nix/devshell";
          treefmt-nix.follows = "agent-skills-nixpkgs/document-skills/treefmt-nix";
          document-skills.follows = "agent-skills-nixpkgs/document-skills";
        };
        typescript-skills.inputs = {
          devshell.follows = "agent-skills-nix/devshell";
          treefmt-nix.follows = "agent-skills-nixpkgs/document-skills/treefmt-nix";
          document-skills.follows = "agent-skills-nixpkgs/document-skills";
        };
        writing-skills.inputs = {
          devshell.follows = "agent-skills-nix/devshell";
          treefmt-nix.follows = "agent-skills-nixpkgs/document-skills/treefmt-nix";
          document-skills.follows = "agent-skills-nixpkgs/document-skills";
        };
        xtdb-skills.inputs = {
          devshell.follows = "agent-skills-nix/devshell";
          treefmt-nix.follows = "agent-skills-nixpkgs/document-skills/treefmt-nix";
          document-skills.follows = "agent-skills-nixpkgs/document-skills";
          skill-authoring-skills.follows = "agent-skills-nixpkgs/skill-authoring-skills";
        };
      };
    };

    cljfmt = {
      url = "github:nhooey/nix-cljfmt";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-utils.inputs.systems.follows = "systems";
        devshell.follows = "agent-skills-nix/devshell";
        treefmt-nix.follows = "agent-skills-nixpkgs/document-skills/treefmt-nix";
        clj-nix.inputs = {
          nixpkgs.follows = "nixpkgs";
          devshell.follows = "agent-skills-nix/devshell";
          nix-fetcher-data.inputs.flake-parts.follows = "flake-parts";
        };
      };
    };

    declarative-plans = {
      url = "github:nhooey/declarative-plans";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
      };
    };

    # Crane/Rust flakes (`git-marshal`, `git-worktree-manager`,
    # `nix-flake-bump-cascade`) keep their own `nixpkgs` and `crane` pins
    # (no `nixpkgs.follows` or `crane.follows`) so `craneLib.buildDepsOnly`
    # derivations stay cache-aligned with upstream builds across independent
    # nixpkgs bumps.
    git-marshal = {
      url = "github:nhooey/git-marshal";
      inputs = {
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
      };
    };

    git-worktree-manager = {
      url = "github:nhooey/git-worktree-manager";
      inputs = {
        cli-plugins.follows = "git-marshal/cli-plugins";
        devshell.follows = "agent-skills-nix/devshell";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
        treefmt-nix.follows = "agent-skills-nixpkgs/document-skills/treefmt-nix";
      };
    };

    jellyfin-settings = {
      url = "github:nhooey/jellyfin-settings";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
      };
    };

    nix-devshell-cached-exports = {
      url = "github:nhooey/nix-devshell-cached-exports";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        devshell.follows = "agent-skills-nix/devshell";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
        treefmt-nix.follows = "agent-skills-nixpkgs/document-skills/treefmt-nix";
        document-skills.follows = "agent-skills-nixpkgs/document-skills";
      };
    };

    nix-flake-bump-cascade = {
      url = "github:nhooey/nix-flake-bump-cascade";
      inputs = {
        # Keeps its own `agent-skills-nix` pin because its devshell still
        # imports the removed `devshellSkills` / `devshellSkillsHook` API;
        # deduplicate its transitive inputs onto the shared nodes instead.
        agent-skills-nix.inputs = {
          devshell.follows = "agent-skills-nix/devshell";
          document-skills.follows = "agent-skills-nixpkgs/document-skills";
        };
        cli-plugins.follows = "git-marshal/cli-plugins";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
        treefmt-nix.follows = "agent-skills-nixpkgs/document-skills/treefmt-nix";
      };
    };

    nix-jetbrains-project-setup = {
      url = "github:nhooey/nix-jetbrains-project-setup";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        agent-skill-flake.follows = "cljfmt/agent-skill-flake";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
        treefmt-nix.follows = "agent-skills-nixpkgs/document-skills/treefmt-nix";
        document-skills.follows = "agent-skills-nixpkgs/document-skills";
      };
    };
  };

  outputs =
    {
      nixpkgs,
      flake-parts,
      systems,
      agent-skills-nix,
      ...
    }@inputs:
    let
      inherit (nixpkgs) lib;

      # Inputs that power this flake itself, not downstream package repos.
      # Everything else in `inputs` is treated as an aggregated repo.
      # `agent-skills-nix`, the builder library behind `darwinModules.default`,
      # is aggregated too.
      infrastructureInputs = [
        "self"
        "nixpkgs"
        "flake-parts"
        "systems"
      ];

      aggregatedInputs = builtins.removeAttrs inputs infrastructureInputs;

      # Every aggregated input's `field` for `system`, merged, with the
      # `default` alias each flake exports stripped (or promoted to the
      # input's name when it is the only one); see lib/aggregated-for.nix.
      aggregatedFor = import ./lib/aggregated-for.nix {
        inherit lib;
        metaKeys = [ "default" ];
      } aggregatedInputs;
    in
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        inputs.flake-parts.flakeModules.partitions
      ];

      systems = import systems;

      partitionedAttrs = {
        checks = "dev";
        devShells = "dev";
        formatter = "dev";
      };

      partitions.dev = {
        extraInputsFlake = ./dev;
        module = {
          _module.args.aggregatedInputs = aggregatedInputs;
          imports = [ ./dev/flake-module.nix ];
        };
      };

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
          system,
          ...
        }:
        let
          localAttrs = import ./default.nix { inherit pkgs; };

          # `background-items`, the command behind darwinModules.background-items,
          # exposed on Darwin so `nix run .#background-items -- --check` works
          # without the module.
          backgroundItemsPackage = lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
            background-items = pkgs.callPackage ./modules/background-items/package.nix { };
          };

          composableWrappers = pkgs.callPackage ./pkgs/composable-cli-wrapper { };
        in
        {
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
        };
    };
}
