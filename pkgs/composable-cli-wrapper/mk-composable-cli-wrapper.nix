# mkComposableCliWrapper — native Nix builder for composable AI CLI wrapper stacks.
#
# Composes standalone, shellcheck-linted scripts via `writeShellApplication`
# and `symlinkJoin` without adding external wrapper-framework flake inputs:
#
#   bin/<name>           -> interactive fast-fail guard (routes interactive TTY
#                           sessions through `agentelegraph launch --bin <inner>`)
#   bin/<name>-unwrapped -> permanent escape hatch directly to the underlying
#                           binary (pinned default path on Darwin, PATH fallback
#                           elsewhere)
#
# An optional inner layer (`mkInnerBin` or `innerBin`) sits between the guard
# and `<name>-unwrapped`, receiving the exact unwrapped store path instead of
# walking PATH.
{
  lib,
  symlinkJoin,
  writeShellApplication,
  coreutils,
  curl,
}:

{
  name,
  envPrefix ? lib.toUpper (builtins.replaceStrings [ "-" ] [ "_" ] name),
  unwrappedDefaultPath ? "",
  mkInnerBin ? null,
  innerBin ? null,
  extraPaths ? [ ],
  headlessFlags ? [
    "--help"
    "-h"
    "--version"
    "-V"
    "-v"
  ],
  bypassSubcommands ? [ ],
  brokerUrl ? "http://127.0.0.1:7337/healthz",
  healthzTimeout ? "0.3",
  fastFailSeconds ? "3",
  description ? "Composable wrapper stack for ${name} with ${name}-unwrapped escape hatch",
}:
let
  unwrappedPkg = writeShellApplication {
    name = "${name}-unwrapped";
    runtimeInputs = [ ];
    runtimeEnv = {
      WRAPPER_CLI_NAME = name;
      WRAPPER_UNWRAPPED_DEFAULT = unwrappedDefaultPath;
      WRAPPER_REALPATH_BIN = "${coreutils}/bin/realpath";
      WRAPPER_DIRNAME_BIN = "${coreutils}/bin/dirname";
    };
    text = builtins.readFile ./scripts/unwrapped-shim.sh;
    meta = {
      description = "Unwrapped escape hatch for ${name}";
      mainProgram = "${name}-unwrapped";
    };
  };

  unwrappedBin = "${unwrappedPkg}/bin/${name}-unwrapped";

  innerValue =
    if mkInnerBin != null then
      mkInnerBin unwrappedBin
    else if innerBin != null then
      innerBin
    else
      unwrappedBin;

  resolvedInnerBin =
    if lib.isDerivation innerValue then lib.getExe innerValue else toString innerValue;

  guardPkg = writeShellApplication {
    name = name;
    runtimeInputs = [
      coreutils
      curl
    ];
    runtimeEnv = {
      WRAPPER_CLI_NAME = name;
      WRAPPER_ENV_PREFIX = envPrefix;
      WRAPPER_UNWRAPPED_BIN = unwrappedBin;
      WRAPPER_INNER_BIN = resolvedInnerBin;
      WRAPPER_HEADLESS_FLAGS = lib.concatStringsSep " " headlessFlags;
      WRAPPER_BYPASS_SUBCOMMANDS = lib.concatStringsSep " " bypassSubcommands;
      WRAPPER_BROKER_URL = brokerUrl;
      WRAPPER_HEALTHZ_TIMEOUT = healthzTimeout;
      WRAPPER_FAST_FAIL_SECONDS = fastFailSeconds;
    };
    text = builtins.readFile ./scripts/interactive-guard.sh;
    meta = {
      inherit description;
      mainProgram = name;
    };
  };
in
symlinkJoin {
  name = "${name}-composable-wrapper";
  paths = [
    guardPkg
    unwrappedPkg
  ]
  ++ extraPaths;
  passthru = {
    unwrapped = unwrappedPkg;
    guard = guardPkg;
    inner = innerValue;
    innerBin = resolvedInnerBin;
  };
  meta = {
    inherit description;
    mainProgram = name;
  };
}
