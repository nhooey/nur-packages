#!/usr/bin/env bash
# multi-gitter-wrapper.sh — guarded wrapper around multi-gitter for
# independent non-DAG mechanical sweeps.
#
# Enforces safe git/push/concurrency flags:
#   run:   --git-type cmd --ssh-auth --fetch-depth 0 --concurrent 2 --manual-commit --push-only
#   print: --git-type cmd --ssh-auth --fetch-depth 0 --concurrent 2
#
# Rejects unsafe flags and overrides before invoking multi-gitter.
# Packaged via pkgs.writeShellApplication.

set -euo pipefail

die() {
  printf 'multi-gitter: error: %s\n' "$1" >&2
  exit 2
}

is_false_literal() {
  case "${1,,}" in
  false | 0 | no | off) return 0 ;;
  *) return 1 ;;
  esac
}

validate_git_type() {
  local val=$1
  if [ "$val" != "cmd" ]; then
    die "unsafe --git-type '${val}' is not allowed; only '--git-type cmd' is permitted"
  fi
}

validate_fetch_depth() {
  local val=$1
  if [ "$val" != "0" ]; then
    die "unsafe --fetch-depth '${val}' is not allowed; '--fetch-depth 0' is enforced"
  fi
}

validate_concurrent() {
  local val=$1
  case "$val" in
  '' | *[!0-9]*)
    die "invalid --concurrent '${val}'; expected integer 1 or 2"
    ;;
  esac
  if [ "$val" -lt 1 ] || [ "$val" -gt 2 ]; then
    die "unsafe --concurrent '${val}' exceeds allowed cap of 2"
  fi
}

validate_conflict_strategy() {
  local val=$1
  if [ "$val" != "skip" ]; then
    die "unsafe --conflict-strategy '${val}' is not allowed; only 'skip' is permitted (replace force-pushes)"
  fi
}

validate_args() {
  local i=0
  local args=("$@")
  local n=${#args[@]}
  local arg next val

  while [ "$i" -lt "$n" ]; do
    arg=${args[$i]}
    if [ "$arg" = "--" ]; then
      break
    fi

    case "$arg" in
    --git-type)
      i=$((i + 1))
      if [ "$i" -ge "$n" ]; then
        die "--git-type requires a value"
      fi
      validate_git_type "${args[$i]}"
      ;;
    --git-type=*)
      validate_git_type "${arg#--git-type=}"
      ;;
    --no-verify | --no-verify=*)
      die "unsafe flag '${arg}' is not allowed; git hooks must remain enabled"
      ;;
    --force | --force=* | -f | -f=*)
      die "unsafe flag '${arg}' is not allowed"
      ;;
    --fetch-depth)
      i=$((i + 1))
      if [ "$i" -ge "$n" ]; then
        die "--fetch-depth requires a value"
      fi
      validate_fetch_depth "${args[$i]}"
      ;;
    --fetch-depth=*)
      validate_fetch_depth "${arg#--fetch-depth=}"
      ;;
    --concurrent | -C)
      i=$((i + 1))
      if [ "$i" -ge "$n" ]; then
        die "${arg} requires a value"
      fi
      validate_concurrent "${args[$i]}"
      ;;
    --concurrent=*)
      validate_concurrent "${arg#--concurrent=}"
      ;;
    -C=*)
      validate_concurrent "${arg#-C=}"
      ;;
    --conflict-strategy)
      i=$((i + 1))
      if [ "$i" -ge "$n" ]; then
        die "--conflict-strategy requires a value"
      fi
      validate_conflict_strategy "${args[$i]}"
      ;;
    --conflict-strategy=*)
      validate_conflict_strategy "${arg#--conflict-strategy=}"
      ;;
    --skip-pr)
      die "unsafe flag '--skip-pr' is not allowed; '--push-only' is enforced"
      ;;
    --skip-pr=*)
      val=${arg#--skip-pr=}
      if ! is_false_literal "$val"; then
        die "unsafe flag '${arg}' is not allowed; '--push-only' is enforced"
      fi
      ;;
    --fork)
      die "flag '--fork' is incompatible with enforced '--push-only'"
      ;;
    --fork=*)
      val=${arg#--fork=}
      if ! is_false_literal "$val"; then
        die "flag '${arg}' is incompatible with enforced '--push-only'"
      fi
      ;;
    --pr-auto-merge)
      die "unsafe flag '--pr-auto-merge' is not allowed"
      ;;
    --pr-auto-merge=*)
      val=${arg#--pr-auto-merge=}
      if ! is_false_literal "$val"; then
        die "unsafe flag '${arg}' is not allowed"
      fi
      ;;
    --ssh-auth=* | --manual-commit=* | --push-only=*)
      next=${arg%%=*}
      val=${arg#*=}
      if is_false_literal "$val"; then
        die "cannot disable enforced flag '${next}'"
      fi
      ;;
    esac

    i=$((i + 1))
  done
}

has_help_flag() {
  local arg
  for arg in "$@"; do
    if [ "$arg" = "--" ]; then
      return 1
    fi
    if [ "$arg" = "--help" ] || [ "$arg" = "-h" ]; then
      return 0
    fi
  done
  return 1
}

main() {
  local bin=${MULTI_GITTER_BIN:-${MULTI_GITTER_DEFAULT_BIN:?MULTI_GITTER_DEFAULT_BIN must be set}}

  if [ "$#" -eq 0 ]; then
    exec "$bin"
  fi

  local subcommand=$1
  case "$subcommand" in
  --help | -h | help | version | --version | completion)
    exec "$bin" "$@"
    ;;
  run)
    shift
    if has_help_flag "$@"; then
      exec "$bin" run "$@"
    fi
    validate_args "$@"
    exec "$bin" run \
      --git-type cmd \
      --ssh-auth \
      --fetch-depth 0 \
      --concurrent 2 \
      --manual-commit \
      --push-only \
      "$@"
    ;;
  print)
    shift
    if has_help_flag "$@"; then
      exec "$bin" print "$@"
    fi
    validate_args "$@"
    exec "$bin" print \
      --git-type cmd \
      --ssh-auth \
      --fetch-depth 0 \
      --concurrent 2 \
      "$@"
    ;;
  *)
    validate_args "$@"
    exec "$bin" "$@"
    ;;
  esac
}

main "$@"
