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
      # this flake's packages; see tools/nur-packages.
      nurPackagesTool = pkgs.callPackage ../tools/nur-packages/package.nix { };
      selfPackages = self.packages.${system};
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
        aggregated-for = import ../tests/aggregated-for { inherit pkgs; };

        readme-inputs-sync = import ../tests/readme-inputs-sync {
          inherit pkgs;
          readmePath = ../README.md;
          expectedInputs = builtins.attrNames aggregatedInputs;
        };

        nur-packages-shellcheck =
          pkgs.runCommand "nur-packages-shellcheck" { nativeBuildInputs = [ pkgs.shellcheck ]; }
            ''
              cd ${../.}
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
              cp -r ${../.} src
              chmod -R u+w src
              cd src
              patchShebangs tests/nur-packages
              NP_SCRIPT=${lib.getExe nurPackagesTool} bats tests/nur-packages/unit.bats
              touch $out
            '';

        composable-cli-wrapper-shellcheck =
          pkgs.runCommand "composable-cli-wrapper-shellcheck" { nativeBuildInputs = [ pkgs.shellcheck ]; }
            ''
              cd ${../.}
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
              cp -r ${../.} src
              chmod -R u+w src
              cd src
              patchShebangs pkgs/composable-cli-wrapper/scripts tests/composable-cli-wrapper
              AGY_PKG=${selfPackages.agy} \
              CLAUDE_PKG=${selfPackages.claude} \
              CODEX_PKG=${selfPackages.codex} \
              OPENCODE_PKG=${selfPackages.opencode} \
                bats tests/composable-cli-wrapper/unit.bats
              touch $out
            '';
      }
      // lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
        background-items = selfPackages.background-items;

        background-items-shellcheck =
          pkgs.runCommand "background-items-shellcheck" { nativeBuildInputs = [ pkgs.shellcheck ]; }
            ''
              cd ${../.}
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
              cp -r ${../.} src
              chmod -R u+w src
              cd src
              patchShebangs tests/background-items
              export HOME=$TMPDIR/home
              mkdir -p "$HOME"
              BI_SCRIPT=${lib.getExe selfPackages.background-items} bats tests/background-items/unit.bats
              touch $out
            '';

        # The module evaluated against stubs of the nix-darwin options it
        # reads and sets; see tests/background-items/darwin-module.nix.
        background-items-darwin-module = import ../tests/background-items/darwin-module.nix {
          inherit pkgs;
        };
      };
    };
}
