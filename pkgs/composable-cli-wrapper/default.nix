# Composable CLI wrapper builder and pre-wired AI CLI packages:
# `agy`, `claude`, `codex`, and `opencode` (plus their `*-unwrapped` escape
# hatches).
{
  lib,
  pkgs,
  callPackage,
  writeShellApplication,
  coreutils,
  git,
  jq,
  claudeInNixDevshell ? null,
}:
let
  mkComposableCliWrapper = callPackage ./mk-composable-cli-wrapper.nix { };

  system = pkgs.stdenv.hostPlatform.system;

  homebrewPathFor =
    name:
    if system == "aarch64-darwin" then
      "/opt/homebrew/bin/${name}"
    else if system == "x86_64-darwin" then
      "/usr/local/bin/${name}"
    else
      "";

  agy = mkComposableCliWrapper {
    name = "agy";
    envPrefix = "AGY";
    unwrappedDefaultPath = homebrewPathFor "agy";
    mkInnerBin =
      unwrappedBin:
      writeShellApplication {
        name = "agy-env";
        runtimeInputs = [
          coreutils
          git
          jq
        ];
        runtimeEnv = {
          AGY_TARGET_BIN = unwrappedBin;
        };
        text = builtins.readFile ./scripts/agy-env.sh;
        meta = {
          description = "Deterministic inner environment, skills, Seatbelt, and devshell layer for agy";
          mainProgram = "agy-env";
        };
      };
    headlessFlags = [
      "--print"
      "-p"
      "--help"
      "-h"
      "--version"
      "-V"
      "-v"
    ];
    bypassSubcommands = [
      "mcp"
      "plugin"
      "plugins"
      "auth"
      "login"
      "logout"
      "config"
      "doctor"
      "acp"
      "conversations"
      "agent"
      "agents"
      "changelog"
      "help"
      "install"
      "mic-serve"
      "models"
      "remote-control"
      "update"
      "usage"
    ];
    description = "Composable wrapper stack for Antigravity CLI (agy) with agy-unwrapped escape hatch";
  };

  claude = mkComposableCliWrapper {
    name = "claude";
    envPrefix = "CLAUDE";
    unwrappedDefaultPath = homebrewPathFor "claude";
    mkInnerBin =
      if claudeInNixDevshell != null then
        unwrappedBin:
        claudeInNixDevshell.override {
          realClaude = unwrappedBin;
        }
      else
        null;
    headlessFlags = [
      "--print"
      "-p"
      "--output-format"
      "--help"
      "-h"
      "--version"
      "-V"
      "-v"
    ];
    bypassSubcommands = [
      "mcp"
      "plugin"
      "plugins"
      "auth"
      "login"
      "logout"
      "config"
      "doctor"
      "setup-token"
      "update"
      "migrate-installer"
      "install"
      "help"
    ];
    description = "Composable wrapper stack for Claude Code CLI with claude-unwrapped escape hatch";
  };

  codex = mkComposableCliWrapper {
    name = "codex";
    envPrefix = "CODEX";
    unwrappedDefaultPath = homebrewPathFor "codex";
    headlessFlags = [
      "--help"
      "-h"
      "--version"
      "-V"
      "-v"
    ];
    bypassSubcommands = [
      "exec"
      "mcp"
      "review"
      "login"
      "logout"
      "completion"
      "features"
      "sandbox"
      "app-server"
      "help"
    ];
    description = "Composable wrapper stack for Codex CLI with codex-unwrapped escape hatch";
  };

  opencode = mkComposableCliWrapper {
    name = "opencode";
    envPrefix = "OPENCODE";
    unwrappedDefaultPath = homebrewPathFor "opencode";
    headlessFlags = [
      "--help"
      "-h"
      "--version"
      "-V"
      "-v"
    ];
    bypassSubcommands = [
      "run"
      "serve"
      "acp"
      "auth"
      "models"
      "agent"
      "mcp"
      "export"
      "import"
      "stats"
      "upgrade"
      "uninstall"
      "web"
      "attach"
      "debug"
      "pr"
      "github"
      "help"
    ];
    description = "Composable wrapper stack for OpenCode CLI with opencode-unwrapped escape hatch";
  };
in
{
  inherit
    mkComposableCliWrapper
    agy
    claude
    codex
    opencode
    ;
  agy-unwrapped = agy.unwrapped;
  claude-unwrapped = claude.unwrapped;
  codex-unwrapped = codex.unwrapped;
  opencode-unwrapped = opencode.unwrapped;
}
