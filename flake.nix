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
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    # Shared infrastructure inputs declared once at the root so every input
    # below can `follows` them to a single node, collapsing the duplicated
    # nix-systems / flake-parts / treefmt-nix subtrees that otherwise bloat
    # flake.lock. Listed in `infrastructureInputs` below so they are not
    # mistaken for aggregated package repos.
    systems.url = "github:nix-systems/default";
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    crane.url = "github:ipetkov/crane";

    claude-in-nix-devshell = {
      url = "github:nhooey/claude-in-nix-devshell";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        systems.follows = "systems";
        flake-parts.follows = "flake-parts";
        treefmt-nix.follows = "treefmt-nix";
        agent-skill-flake.follows = "agent-skills-nix";
      };
    };

    cljfmt = {
      url = "github:nhooey/nix-cljfmt";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # numtide/devshell — hosts the dev-shell defined in `outputs.devShells`
    # below. Infrastructure-only (no packages to aggregate).
    devshell = {
      url = "github:numtide/devshell";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Source of `darwinModules.default` below. Not aggregated as a package
    # repo — it exposes `darwinModules` / `lib`, no `packages`. The dev-shell
    # skill set lives in the runtime `skills-devshell/` sub-flake (invoked by
    # the dev shell via `agent-skills-nix.lib.devshellSkillsHook`), which
    # keeps the skill mesh out of this root's lock.
    agent-skills-nix = {
      url = "github:nhooey/agent-skills-nix";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        systems.follows = "systems";
        flake-parts.follows = "flake-parts";
        treefmt-nix.follows = "treefmt-nix";
        devshell.follows = "devshell";
        document-skills.follows = "agent-skills-nixpkgs/document-skills";
      };
    };

    gradle2nix = {
      url = "github:nhooey/gradle2nix/v2_bugfix-remove-param-console-plain";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-devshell-cached-exports = {
      url = "github:nhooey/nix-devshell-cached-exports";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        systems.follows = "systems";
        flake-parts.follows = "flake-parts";
        treefmt-nix.follows = "treefmt-nix";
        agent-skill-flake.follows = "agent-skills-nix";
      };
    };

    jellyfin-settings = {
      url = "github:nhooey/jellyfin-settings";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        systems.follows = "systems";
        flake-parts.follows = "flake-parts";
        treefmt-nix.follows = "treefmt-nix";
        agent-skill-flake.follows = "agent-skills-nix";
      };
    };

    nix-jetbrains-project-setup = {
      url = "github:nhooey/nix-jetbrains-project-setup";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.systems.follows = "systems";
      inputs.flake-parts.follows = "flake-parts";
      inputs.treefmt-nix.follows = "treefmt-nix";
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
        systems.follows = "systems";
        flake-parts.follows = "flake-parts";
        treefmt-nix.follows = "treefmt-nix";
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
        skill-authoring-skills.inputs.document-skills.follows = "agent-skills-nixpkgs/document-skills";
        software-design-skills.inputs.document-skills.follows = "agent-skills-nixpkgs/document-skills";
        typescript-skills.inputs.document-skills.follows = "agent-skills-nixpkgs/document-skills";
        writing-skills.inputs.document-skills.follows = "agent-skills-nixpkgs/document-skills";
        xtdb-skills.inputs = {
          document-skills.follows = "agent-skills-nixpkgs/document-skills";
          skill-authoring-skills.follows = "agent-skills-nixpkgs/skill-authoring-skills";
        };
      };
    };

    git-worktree-manager = {
      url = "github:nhooey/git-worktree-manager";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        systems.follows = "systems";
        flake-parts.follows = "flake-parts";
        treefmt-nix.follows = "treefmt-nix";
        agent-skills-nix.follows = "agent-skills-nix";
        crane.follows = "crane";
      };
    };

    git-marshal = {
      url = "github:nhooey/git-marshal";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        systems.follows = "systems";
        flake-parts.follows = "flake-parts";
        treefmt-nix.follows = "treefmt-nix";
        agent-skills-nix.follows = "agent-skills-nix";
        crane.follows = "crane";
      };
    };

    nix-flake-bump-cascade = {
      url = "github:nhooey/nix-flake-bump-cascade";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        systems.follows = "systems";
        flake-parts.follows = "flake-parts";
        treefmt-nix.follows = "treefmt-nix";
        agent-skills-nix.follows = "agent-skills-nix";
        crane.follows = "crane";
      };
    };

    declarative-plans = {
      url = "github:nhooey/declarative-plans";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        systems.follows = "systems";
        flake-parts.follows = "flake-parts";
      };
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      gradle2nix,
      agent-skills-nix,
      ...
    }@inputs:
    let
      lib = nixpkgs.lib;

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
        "systems"
        "flake-parts"
        "treefmt-nix"
        "crane"
        "devshell"
        "gradle2nix"
      ];

      aggregatedInputs = builtins.removeAttrs inputs infrastructureInputs;

      # Restrict to systems gradle2nix actually has a builder for; otherwise
      # evaluating `legacyPackages.${system}` on an unsupported host errors.
      forAllSystems = lib.genAttrs (builtins.attrNames gradle2nix.builders);

      pkgsFor = system: import nixpkgs { inherit system; };

      localAttrsFor =
        system:
        import ./default.nix {
          pkgs = pkgsFor system;
          buildGradlePackage = gradle2nix.builders.${system}.buildGradlePackage;
        };

      # Every aggregated input's `field` for `system`, merged, with the
      # `default` alias each flake exports stripped (or promoted to the
      # input's name when it is the only one); see lib/aggregated-for.nix.
      aggregatedFor = import ./lib/aggregated-for.nix {
        inherit lib;
        metaKeys = [ "default" ];
      } aggregatedInputs;

      # Root-side wiring for the runtime `skills-devshell/` sub-flake. The skill
      # set itself (git/GitHub pack + agent-skills-nixpkgs' `authoring`
      # combination + the nix-bump skill from nix-skills) is defined in
      # `skills-devshell/flake.nix` and invoked via `nix run
      # "$PRJ_ROOT/skills-devshell#..."` at runtime, so the skill sources stay
      # out of this root's lock. `devshellSkills.startup` is the reconcile
      # snippet; `devshellSkills.commands` are the repo-agnostic
      # `skills`-category dev-shell commands.
      devshellSkills = agent-skills-nix.lib.devshellSkillsHook { };

      # One treefmt configuration behind both `nix fmt` (the dev shell's `fmt`
      # command) and the `formatting` check.
      treefmtFor =
        system:
        inputs.treefmt-nix.lib.evalModule (pkgsFor system) {
          projectRootFile = "flake.nix";
          programs = {
            nixfmt.enable = true;
            shfmt = {
              enable = true;
              indent_size = 2;
            };
          };
          settings.formatter.shfmt.includes = [
            "tests/background-items/stubs/*"
            "tests/composable-cli-wrapper/stubs/*"
            "tests/nur-packages/stubs/*"
          ];
          settings.global.excludes = [
            ".agents/**"
            ".claude/**"
            "*.bats"
          ];
        };

      # `nur-packages`, the dev shell's command for listing and building
      # this flake's packages; see tools/nur-packages.
      nurPackagesToolFor = system: (pkgsFor system).callPackage ./tools/nur-packages/package.nix { };

      # `background-items`, the command behind darwinModules.background-items,
      # exposed on Darwin so `nix run .#background-items -- --check` works
      # without the module.
      isDarwin = lib.hasSuffix "-darwin";
      backgroundItemsPackageFor =
        system:
        lib.optionalAttrs (isDarwin system) {
          background-items = (pkgsFor system).callPackage ./modules/background-items/package.nix { };
        };

    in
    {
      legacyPackages = forAllSystems (
        system: localAttrsFor system // aggregatedFor "legacyPackages" system
      );

      packages = forAllSystems (
        system:
        let
          pkgs = pkgsFor system;
          base =
            lib.filterAttrs (_: lib.isDerivation) (localAttrsFor system)
            // aggregatedFor "packages" system
            // backgroundItemsPackageFor system;
          # On Darwin, pin the shim's real-claude lookup to the Homebrew
          # path so GUI-launched callers (JetBrains plugin, Dock, launchd)
          # find a working `claude` without depending on the inherited
          # PATH. Runtime `CLAUDE_NIX_EXECUTABLE=…` still wins.
          homebrewClaude =
            if system == "aarch64-darwin" then
              "/opt/homebrew/bin/claude"
            else if system == "x86_64-darwin" then
              "/usr/local/bin/claude"
            else
              null;
          composableWrappers = pkgs.callPackage ./pkgs/composable-cli-wrapper {
            claudeInNixDevshell = base.claude-in-nix-devshell or null;
          };
        in
        base
        // lib.optionalAttrs (homebrewClaude != null && base ? claude-in-nix-devshell) {
          claude-in-nix-devshell = base.claude-in-nix-devshell.override {
            realClaude = homebrewClaude;
          };
        }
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
        }
      );

      lib.mkComposableCliWrapper =
        pkgs: pkgs.callPackage ./pkgs/composable-cli-wrapper/mk-composable-cli-wrapper.nix { };

      # numtide/devshell-backed dev shell. Its install-skills startup hook
      # reconciles the dev-shell skill set (authoring + git-skills pack + the
      # nix-bump skill) at project scope under a single owner by invoking the
      # runtime `skills-devshell/` sub-flake; the `skills`-category commands
      # (purge / lock-bump) come from the same hook. `$PRJ_ROOT` is exported by
      # numtide/devshell, so the system-agnostic `nix run "$PRJ_ROOT/..."`
      # strings work regardless of CWD — no per-system splicing needed.
      devShells = forAllSystems (system: {
        default = inputs.devshell.legacyPackages.${system}.mkShell {
          name = "nur-packages";
          motd = ''
            {bold}{14}🚀 Entering nur-packages dev shell{reset}
            Run {bold}menu{reset} to list available commands.
          '';
          devshell.startup.install-skills.text = devshellSkills.startup;
          commands = [
            {
              category = "dev";
              package = nurPackagesToolFor system;
              help = "List (`list`) and build (`build <package>...`) this flake's packages";
            }
          ]
          ++ devshellSkills.standardCommands
          ++ devshellSkills.commands;
        };
      });

      # Home Manager modules re-exported from aggregated repos, so a
      # consumer of this flake needs no extra input to use them:
      #     imports = [ inputs.nur-packages.homeModules.nix-jetbrains-project-setup ];
      homeModules.nix-jetbrains-project-setup = inputs.nix-jetbrains-project-setup.homeModules.default;

      # services.jellyfin-settings: declares Jellyfin's settings and applies
      # them through its REST API from a background job:
      #     imports = [ inputs.nur-packages.homeModules.jellyfin-settings ];
      homeModules.jellyfin-settings = inputs.jellyfin-settings.homeModules.default;

      # nix-darwin modules re-exported the same way. This one schedules
      # `nix-devshell-cached-exports --prune` from a launchd user agent,
      # Sunday 03:00 by default, ahead of nix-darwin's 03:15 `nix.gc`:
      #     imports = [ inputs.nur-packages.darwinModules.nix-devshell-cached-exports ];
      #     services.nix-devshell-cached-exports.prune = { enable = true; user = "<name>"; };
      darwinModules.nix-devshell-cached-exports =
        inputs.nix-devshell-cached-exports.darwinModules.default;

      # services.background-items: keeps the launchd jobs it lists on, off or
      # absent (and nothing else), keeps a list of apps open at login, and
      # names nix-darwin's own jobs in System Settings' Login Items list:
      #     imports = [ inputs.nur-packages.darwinModules.background-items ];
      #     services.background-items = { enable = true; items = { ... }; };
      darwinModules.background-items = ./modules/background-items;

      formatter = forAllSystems (system: (treefmtFor system).config.build.wrapper);

      # `formatting`, `aggregated-for` and the `nur-packages` command's
      # checks on every system; the darwinModules.background-items checks on
      # Darwin only, since that command drives launchctl and osascript.
      # `nix flake check` runs them.
      checks = forAllSystems (
        system:
        let
          pkgs = pkgsFor system;
          package = self.packages.${system}.background-items;
        in
        {
          formatting = (treefmtFor system).config.build.check self;
          aggregated-for = import ./tests/aggregated-for { inherit pkgs; };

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
                NP_SCRIPT=${lib.getExe (nurPackagesToolFor system)} bats tests/nur-packages/unit.bats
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
                AGY_PKG=${self.packages.${system}.agy} \
                CLAUDE_PKG=${self.packages.${system}.claude} \
                CODEX_PKG=${self.packages.${system}.codex} \
                OPENCODE_PKG=${self.packages.${system}.opencode} \
                  bats tests/composable-cli-wrapper/unit.bats
                touch $out
              '';
        }
        // lib.optionalAttrs (isDarwin system) {
          background-items = package;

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
                BI_SCRIPT=${lib.getExe package} bats tests/background-items/unit.bats
                touch $out
              '';

          # The module evaluated against stubs of the nix-darwin options it
          # reads and sets; see tests/background-items/darwin-module.nix.
          background-items-darwin-module = import ./tests/background-items/darwin-module.nix {
            inherit pkgs;
          };
        }
      );

      # Drop-in nix-darwin module: wires agent-skills-nix's user-activation
      # hook so `darwin-rebuild switch` reconciles `~/.claude/skills/<name>` for
      # every skill the consumer puts in `environment.systemPackages`. Pure
      # enabler — installs nothing on its own. The consumer (e.g. a nix-darwin
      # module) lists which packages to install, just like any other
      # package; agent-skills-nix's auto-discovery picks up the ones carrying
      # `passthru.isFlakeSkill` (set by `agent-skills-nix.lib.mkSkillFlake`)
      # and ignores the rest.
      #
      # Consume with:
      #     imports = [ inputs.nur-packages.darwinModules.default ];
      #     environment.systemPackages = with inputs.nur-packages.packages.${pkgs.system}; [
      #       agent-skill-nhooey-git-hygiene-branch-naming
      #       agent-skill-nhooey-nix-flakes
      #       # ...etc — listed explicitly, never auto-populated
      #     ];
      darwinModules.default =
        { lib, ... }:
        {
          imports = [ agent-skills-nix.darwinModules.default ];
          services.agent-skills-nix = {
            enable = lib.mkDefault true;
            # `scope` is a required, default-less enum upstream; default it to
            # `personal` ($HOME/<agent suffix>) — the value home-manager
            # activations almost always want — so this drop-in module evaluates
            # without forcing every consumer to set it. Still overridable.
            scope = lib.mkDefault "personal";
          };
        };
    };
}
