#!/usr/bin/env bash
# interactive-guard.sh — parameterized interactive wrapper guard for AI CLIs.
#
# Routes interactive TTY chat sessions through:
#   <PREFIX>_WRAPPED=1 agentelegraph launch --bin <inner-bin> <cli-name> -- "$@"
#
# Bypass rules (never enter agentelegraph launch or fast-fail prompt):
#   - <PREFIX>_RAW=1       -> exec <unwrapped-bin> "$@"
#   - <PREFIX>_WRAPPED=1   -> exec <inner-bin> "$@"
#   - non-TTY stdin/stdout -> exec <inner-bin> "$@"
#   - headless/info flags  -> exec <inner-bin> "$@"
#   - non-chat subcommands -> exec <inner-bin> "$@"
#
# Before invoking agentelegraph launch, probes the local broker's /healthz
# endpoint with a ~300ms timeout; if agentelegraph is missing or /healthz
# fails, prints a clear warning to stderr and falls through to <inner-bin>.
#
# If agentelegraph launch exits non-zero (excluding 130 SIGINT and 143 SIGTERM)
# in under WRAPPER_FAST_FAIL_SECONDS (default 3s), prints a loud warning to
# stderr and prompts interactively to continue with <cli-name>-unwrapped or
# abort with Ctrl-C.
#
# Packaged via pkgs.writeShellApplication.

set -euo pipefail

word_in_list() {
  local needle=$1 list=$2 item
  for item in $list; do
    [ "$item" = "$needle" ] && return 0
  done
  return 1
}

matches_headless_flag() {
  local arg=$1 flags=$2 flag
  for flag in $flags; do
    if [ "$arg" = "$flag" ]; then
      return 0
    fi
    case "$flag" in
    --*)
      case "$arg" in
      "${flag}="*) return 0 ;;
      esac
      ;;
    esac
  done
  return 1
}

should_bypass_for_args() {
  local headless_flags=$1 bypass_subcommands=$2
  shift 2
  local arg seen_positional=0
  for arg in "$@"; do
    if [ "$arg" = "--" ]; then
      break
    fi
    if matches_headless_flag "$arg" "$headless_flags"; then
      return 0
    fi
    case "$arg" in
    -*) ;;
    *)
      if [ "$seen_positional" = 0 ]; then
        seen_positional=1
        if word_in_list "$arg" "$bypass_subcommands"; then
          return 0
        fi
      fi
      ;;
    esac
  done
  return 1
}

is_interactive_tty() {
  if [ "${WRAPPER_TEST_FORCE_TTY:-}" = "1" ]; then
    return 0
  fi
  if [ "${WRAPPER_TEST_FORCE_TTY:-}" = "0" ]; then
    return 1
  fi
  [ -t 0 ] && [ -t 1 ]
}

prompt_for_fallback() {
  if [ "${WRAPPER_TEST_PROMPT_STDIN:-}" = "1" ]; then
    IFS= read -r
    return $?
  fi
  if [ -r /dev/tty ]; then
    IFS= read -r </dev/tty
    return $?
  fi
  IFS= read -r
}

main() {
  local cli_name env_prefix unwrapped_bin inner_bin
  local headless_flags bypass_subcommands broker_url healthz_timeout fast_fail_seconds
  local curl_bin raw_var wrapped_var

  cli_name=${WRAPPER_CLI_NAME:?WRAPPER_CLI_NAME must be set}
  env_prefix=${WRAPPER_ENV_PREFIX:?WRAPPER_ENV_PREFIX must be set}
  unwrapped_bin=${WRAPPER_UNWRAPPED_BIN:?WRAPPER_UNWRAPPED_BIN must be set}
  inner_bin=${WRAPPER_INNER_BIN:-$unwrapped_bin}
  headless_flags=${WRAPPER_HEADLESS_FLAGS:-}
  bypass_subcommands=${WRAPPER_BYPASS_SUBCOMMANDS:-}
  broker_url=${AGENTELEGRAPH_HEALTHZ_URL:-${WRAPPER_BROKER_URL:-http://127.0.0.1:7337/healthz}}
  healthz_timeout=${WRAPPER_HEALTHZ_TIMEOUT:-0.3}
  fast_fail_seconds=${WRAPPER_FAST_FAIL_SECONDS:-3}
  curl_bin=${WRAPPER_CURL_BIN:-curl}

  local interactive=0
  if is_interactive_tty; then
    interactive=1
  fi

  local prompt_stdin=${WRAPPER_TEST_PROMPT_STDIN:-}

  unset WRAPPER_CLI_NAME WRAPPER_ENV_PREFIX WRAPPER_UNWRAPPED_BIN \
    WRAPPER_INNER_BIN WRAPPER_HEADLESS_FLAGS WRAPPER_BYPASS_SUBCOMMANDS \
    WRAPPER_BROKER_URL WRAPPER_HEALTHZ_TIMEOUT WRAPPER_FAST_FAIL_SECONDS \
    WRAPPER_CURL_BIN WRAPPER_TEST_FORCE_TTY WRAPPER_TEST_PROMPT_STDIN

  raw_var="${env_prefix}_RAW"
  wrapped_var="${env_prefix}_WRAPPED"

  if [ "${!raw_var:-}" = "1" ]; then
    exec "$unwrapped_bin" "$@"
  fi

  if [ "${!wrapped_var:-}" = "1" ]; then
    exec "$inner_bin" "$@"
  fi

  if [ "$interactive" != "1" ]; then
    exec "$inner_bin" "$@"
  fi

  if should_bypass_for_args "$headless_flags" "$bypass_subcommands" "$@"; then
    exec "$inner_bin" "$@"
  fi

  if ! command -v agentelegraph >/dev/null 2>&1; then
    printf '%s: warning: agentelegraph not found on PATH; running %s directly\n' \
      "$cli_name" "$cli_name" >&2
    exec "$inner_bin" "$@"
  fi

  if ! "$curl_bin" --silent --fail --max-time "$healthz_timeout" "$broker_url" >/dev/null 2>&1; then
    printf '%s: warning: agentelegraph broker unreachable at %s (timeout %ss); running %s directly\n' \
      "$cli_name" "$broker_url" "$healthz_timeout" "$cli_name" >&2
    exec "$inner_bin" "$@"
  fi

  local start_ts status elapsed
  start_ts=$SECONDS
  set +e
  env "${wrapped_var}=1" agentelegraph launch --bin "$inner_bin" "$cli_name" -- "$@"
  status=$?
  set -e
  elapsed=$((SECONDS - start_ts))

  if [ "$status" -eq 0 ] || [ "$status" -eq 130 ] || [ "$status" -eq 143 ]; then
    exit "$status"
  fi

  if [ "$elapsed" -lt "$fast_fail_seconds" ]; then
    printf '\n' >&2
    printf '========================================================================\n' >&2
    printf 'WARNING: %s wrapper (agentelegraph launch) failed fast!\n' "$cli_name" >&2
    printf '  Exit code: %s\n' "$status" >&2
    printf '  Elapsed:   %ss (< %ss threshold)\n' "$elapsed" "$fast_fail_seconds" >&2
    printf '========================================================================\n' >&2
    printf '[Enter] continue with %s-unwrapped / [Ctrl-C] abort: ' "$cli_name" >&2
    if WRAPPER_TEST_PROMPT_STDIN="$prompt_stdin" prompt_for_fallback; then
      exec "$unwrapped_bin" "$@"
    fi
  fi

  exit "$status"
}

main "$@"
