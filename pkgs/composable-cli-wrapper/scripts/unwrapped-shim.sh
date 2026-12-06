#!/usr/bin/env bash
# unwrapped-shim.sh — invoke the underlying unwrapped CLI binary directly.
#
# Resolves the pinned default path (e.g. Homebrew on Darwin) when executable,
# otherwise walks PATH skipping this shim and its sibling wrapper in the same
# bin directory. Packaged via pkgs.writeShellApplication.

set -euo pipefail

die() {
  local name=$1 msg=$2
  printf '%s-unwrapped: %s\n' "$name" "$msg" >&2
  exit 127
}

resolve_from_path() {
  local name=$1 realpath_bin=$2 dirname_bin=$3
  local self_path self_dir sibling_real dir candidate candidate_real
  local -a dirs

  self_path=$("$realpath_bin" "${BASH_SOURCE[0]}")
  self_dir=$("$dirname_bin" "${BASH_SOURCE[0]}")
  sibling_real=""
  if [ -e "$self_dir/$name" ]; then
    sibling_real=$("$realpath_bin" "$self_dir/$name" 2>/dev/null || true)
  fi

  IFS=: read -r -a dirs <<<"${PATH:-}"
  for dir in "${dirs[@]}"; do
    [ -n "$dir" ] || continue
    [ "$dir" = "$self_dir" ] && continue
    candidate="$dir/$name"
    [ -x "$candidate" ] && [ ! -d "$candidate" ] || continue
    candidate_real=$("$realpath_bin" "$candidate" 2>/dev/null || printf '%s\n' "$candidate")
    [ "$candidate_real" = "$self_path" ] && continue
    if [ -n "$sibling_real" ] && [ "$candidate_real" = "$sibling_real" ]; then
      continue
    fi
    printf '%s\n' "$candidate"
    return 0
  done

  return 1
}

main() {
  local cli_name default_path realpath_bin dirname_bin test_target target
  cli_name=${WRAPPER_CLI_NAME:?WRAPPER_CLI_NAME must be set}
  default_path=${WRAPPER_UNWRAPPED_DEFAULT:-}
  realpath_bin=${WRAPPER_REALPATH_BIN:-realpath}
  dirname_bin=${WRAPPER_DIRNAME_BIN:-dirname}
  test_target=${WRAPPER_TEST_UNWRAPPED_BIN:-}
  unset WRAPPER_CLI_NAME WRAPPER_UNWRAPPED_DEFAULT WRAPPER_REALPATH_BIN WRAPPER_DIRNAME_BIN WRAPPER_TEST_UNWRAPPED_BIN

  if [ -n "$test_target" ]; then
    exec "$test_target" "$@"
  fi

  if [ -n "$default_path" ] && [ -x "$default_path" ] && [ ! -d "$default_path" ]; then
    exec "$default_path" "$@"
  fi

  target=$(resolve_from_path "$cli_name" "$realpath_bin" "$dirname_bin") || die "$cli_name" "no underlying '$cli_name' executable found on PATH"
  exec "$target" "$@"
}

main "$@"
