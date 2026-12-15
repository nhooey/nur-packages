{
  inputs,
  self,
  aggregatedInputs,
  ...
}:
{
  imports = [
    inputs.devshell.flakeModule
    inputs.treefmt-nix.flakeModule
  ];

  perSystem =
    {
      lib,
      pkgs,
      system,
      ...
    }:
    let
      # `nur-packages`, the dev shell's command for listing and building
      # this flake's packages; see pkgs/nur-packages.
      nurPackagesTool = pkgs.callPackage ../pkgs/nur-packages { };
      selfPackages = self.packages.${system};
    in
    {
      treefmt = {
        projectRootFile = "flake.nix";
        programs = {
          nixf-diagnose = {
            enable = true;
            autoFix = false;
            ignore = [ "sema-primop-removed-prefix" ];
          };
          nixfmt.enable = true;
          shellcheck = {
            enable = true;
            excludes = [ ".envrc" ];
          };
          shfmt = {
            enable = true;
            indent_size = 2;
          };
        };
        settings = {
          formatter = {
            shellcheck.includes = [
              "tests/stubs/background-items/*"
              "tests/stubs/composable-cli-wrapper/*"
              "tests/stubs/multi-gitter/*"
              "tests/stubs/nur-packages/*"
            ];
            shfmt.includes = [
              "tests/stubs/background-items/*"
              "tests/stubs/composable-cli-wrapper/*"
              "tests/stubs/multi-gitter/*"
              "tests/stubs/nur-packages/*"
            ];
          };
          global.excludes = [
            ".agents/**"
            ".claude/**"
            "*.bats"
          ];
        };
      };

      devshells.default = {
        name = "nur-packages";
        motd = ''
          {bold}{14}🚀 Entering nur-packages dev shell{reset}
          Run {bold}menu{reset} to list available commands.
        '';
        commands = [
          # ci
          {
            category = "ci";
            name = "check";
            command = ''nix flake check "$@"'';
            help = "Run the full test suite via nix flake check";
          }

          # dev
          {
            category = "dev";
            name = "fmt";
            command = ''nix fmt "$@"'';
            help = "Format the tree with treefmt (nixfmt + shfmt)";
          }
          {
            category = "dev";
            package = nurPackagesTool;
            help = "List (`list`) and build (`build <package>...`) this flake's packages";
          }

          # maintenance
          {
            category = "maintenance";
            name = "update-flake";
            command = ''nix flake update "$@"'';
            help = "Update all flake inputs and rewrite flake.lock";
          }
        ];
      };

      checks = {
        nix-unit =
          let
            expectedInputsFile = pkgs.writeText "expected-inputs.json" (
              builtins.toJSON (builtins.attrNames aggregatedInputs)
            );
            src = lib.fileset.toSource {
              root = ../.;
              fileset = lib.fileset.unions [
                ../README.md
                ../lib/aggregated-for.nix
                ../tests/unit/unit.nix
              ];
            };
          in
          pkgs.runCommand "nix-unit"
            {
              nativeBuildInputs = [ pkgs.nix-unit ];
            }
            ''
              export HOME="$TMPDIR"
              nix-unit \
                --show-trace \
                --eval-store "$TMPDIR/store" \
                --arg lib 'import ${inputs.nixpkgs}/lib' \
                --argstr readmePath ${src}/README.md \
                --arg expectedInputs 'builtins.fromJSON (builtins.readFile ${expectedInputsFile})' \
                ${src}/tests/unit/unit.nix
              touch "$out"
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
              cp -r ${../.} src
              chmod -R u+w src
              cd src
              patchShebangs tests/stubs/nur-packages
              NP_SCRIPT=${lib.getExe nurPackagesTool} bats tests/unit/nur-packages.bats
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
              cp -r ${../.} src
              chmod -R u+w src
              cd src
              patchShebangs pkgs/composable-cli-wrapper/scripts tests/stubs/composable-cli-wrapper
              AGY_PKG=${selfPackages.agy} \
              CLAUDE_PKG=${selfPackages.claude} \
              CODEX_PKG=${selfPackages.codex} \
              OPENCODE_PKG=${selfPackages.opencode} \
                bats tests/unit/composable-cli-wrapper.bats
              touch $out
            '';

        multi-gitter-unit =
          pkgs.runCommand "multi-gitter-unit"
            {
              nativeBuildInputs = [
                pkgs.bash
                pkgs.bats
                pkgs.coreutils
              ];
            }
            ''
              cp -r ${../.} src
              chmod -R u+w src
              cd src
              patchShebangs tests/stubs/multi-gitter
              MG_SCRIPT=${lib.getExe selfPackages.multi-gitter} bats tests/unit/multi-gitter.bats
              touch $out
            '';
      }
      // lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
        background-items = selfPackages.background-items;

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
              cp -r ${../.} src
              chmod -R u+w src
              cd src
              patchShebangs tests/stubs/background-items
              export HOME=$TMPDIR/home
              mkdir -p "$HOME"
              BI_SCRIPT=${lib.getExe selfPackages.background-items} bats tests/unit/background-items.bats
              touch $out
            '';

        # The module evaluated against stubs of the nix-darwin options it
        # reads and sets; see tests/unit/background-items-darwin-module.nix.
        background-items-darwin-module = import ../tests/unit/background-items-darwin-module.nix {
          inherit pkgs;
        };
      };
    };
}
