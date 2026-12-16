#!/usr/bin/env bats
# Unit tests for pkgs/composable-cli-wrapper/scripts/*.sh and the built
# composable wrapper packages (`agy`, `claude`, `codex`, `opencode`).

setup() {
  here=$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)
  repo_root=$(cd "$here/../.." && pwd)
  guard_script="$repo_root/pkgs/composable-cli-wrapper/scripts/interactive-guard.sh"
  agy_env_script="$repo_root/pkgs/composable-cli-wrapper/scripts/agy-env.sh"
  unwrapped_script="$repo_root/pkgs/composable-cli-wrapper/scripts/unwrapped-shim.sh"
  stubs="$here/../stubs/composable-cli-wrapper"

  export PATH="$stubs:$PATH"
  export STUB_LOG="$BATS_TEST_TMPDIR/stub.log"
  export STUB_CURL_LOG="$BATS_TEST_TMPDIR/curl.log"
  export STUB_CURL_EXIT=0
  export STUB_AGENTELEGRAPH_EXIT=0
  unset STUB_AGENTELEGRAPH_SLEEP STUB_PRINT_ENV
  unset AGY_RAW AGY_WRAPPED CLAUDE_RAW CLAUDE_WRAPPED CODEX_RAW CODEX_WRAPPED OPENCODE_RAW OPENCODE_WRAPPED
  unset AGENTELEGRAPH_HEALTHZ_URL

  : >"$STUB_LOG"
  : >"$STUB_CURL_LOG"
}

run_agy_guard() {
  WRAPPER_CLI_NAME=agy \
    WRAPPER_ENV_PREFIX=AGY \
    WRAPPER_UNWRAPPED_BIN="$stubs/fake-unwrapped" \
    WRAPPER_INNER_BIN="$stubs/fake-inner" \
    WRAPPER_HEADLESS_FLAGS="--print -p --remote-agent --help -h --version -V -v" \
    WRAPPER_BYPASS_SUBCOMMANDS="mcp plugin plugins auth login logout config doctor acp conversations agent agents changelog help install mic-serve models remote-control update usage" \
    WRAPPER_BROKER_URL="http://127.0.0.1:7337/healthz" \
    WRAPPER_HEALTHZ_TIMEOUT="0.3" \
    WRAPPER_FAST_FAIL_SECONDS="${TEST_FAST_FAIL_SECONDS:-3}" \
    WRAPPER_CURL_BIN="$stubs/curl" \
    bash "$guard_script" "$@"
}

# ---------------------------------------------------------------------------
# Escape hatches & recursion guard
# ---------------------------------------------------------------------------

@test "AGY_RAW=1 immediately execs agy-unwrapped and skips inner + agentelegraph" {
  run env AGY_RAW=1 WRAPPER_TEST_FORCE_TTY=1 bash -c '
    export WRAPPER_CLI_NAME=agy WRAPPER_ENV_PREFIX=AGY
    export WRAPPER_UNWRAPPED_BIN="$1/fake-unwrapped" WRAPPER_INNER_BIN="$1/fake-inner"
    export WRAPPER_CURL_BIN="$1/curl"
    exec bash "$2" --version
  ' _ "$stubs" "$guard_script"
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB_LOG")" = "unwrapped: --version" ]
  [ ! -s "$STUB_CURL_LOG" ]
}

@test "AGY_WRAPPED=1 immediately execs inner layer and skips agentelegraph" {
  run env AGY_WRAPPED=1 WRAPPER_TEST_FORCE_TTY=1 bash -c '
    export WRAPPER_CLI_NAME=agy WRAPPER_ENV_PREFIX=AGY
    export WRAPPER_UNWRAPPED_BIN="$1/fake-unwrapped" WRAPPER_INNER_BIN="$1/fake-inner"
    export WRAPPER_CURL_BIN="$1/curl"
    exec bash "$2" "hello"
  ' _ "$stubs" "$guard_script"
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB_LOG")" = "inner: hello" ]
  [ ! -s "$STUB_CURL_LOG" ]
}

# ---------------------------------------------------------------------------
# Bypass rules: non-TTY, headless flags, non-chat subcommands
# ---------------------------------------------------------------------------

@test "non-TTY stdin/stdout bypasses agentelegraph launch" {
  run env WRAPPER_TEST_FORCE_TTY=0 bash -c '
    export WRAPPER_CLI_NAME=agy WRAPPER_ENV_PREFIX=AGY
    export WRAPPER_UNWRAPPED_BIN="$1/fake-unwrapped" WRAPPER_INNER_BIN="$1/fake-inner"
    export WRAPPER_CURL_BIN="$1/curl"
    exec bash "$2" "hello"
  ' _ "$stubs" "$guard_script"
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB_LOG")" = "inner: hello" ]
  [ ! -s "$STUB_CURL_LOG" ]
}

@test "real piped non-TTY without test override bypasses agentelegraph launch" {
  run bash -c '
    export WRAPPER_CLI_NAME=agy WRAPPER_ENV_PREFIX=AGY
    export WRAPPER_UNWRAPPED_BIN="$1/fake-unwrapped" WRAPPER_INNER_BIN="$1/fake-inner"
    export WRAPPER_CURL_BIN="$1/curl"
    printf "hi\n" | bash "$2" "hello"
  ' _ "$stubs" "$guard_script"
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB_LOG")" = "inner: hello" ]
  [ ! -s "$STUB_CURL_LOG" ]
}

@test "headless and info flags bypass agentelegraph launch even on interactive TTY" {
  for flag in --print -p --remote-agent --help -h --version -V -v; do
    : >"$STUB_LOG"
    : >"$STUB_CURL_LOG"
    WRAPPER_TEST_FORCE_TTY=1 run run_agy_guard "$flag" "extra"
    [ "$status" -eq 0 ]
    [ "$(cat "$STUB_LOG")" = "inner: $flag extra" ]
    [ ! -s "$STUB_CURL_LOG" ]
  done
}

@test "agy --remote-agent bypasses agentelegraph launch and execs inner directly" {
  WRAPPER_TEST_FORCE_TTY=1 run run_agy_guard --remote-agent
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB_LOG")" = "inner: --remote-agent" ]
  [ ! -s "$STUB_CURL_LOG" ]

  : >"$STUB_LOG"
  : >"$STUB_CURL_LOG"
  WRAPPER_TEST_FORCE_TTY=1 run run_agy_guard --remote-agent=ws://example.invalid/ws --model fast
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB_LOG")" = "inner: --remote-agent=ws://example.invalid/ws --model fast" ]
  [ ! -s "$STUB_CURL_LOG" ]
}

@test "non-chat subcommands bypass agentelegraph launch even on interactive TTY" {
  for subcmd in mcp plugin plugins auth login logout config doctor acp conversations agent agents changelog help install mic-serve models remote-control update usage; do
    : >"$STUB_LOG"
    : >"$STUB_CURL_LOG"
    WRAPPER_TEST_FORCE_TTY=1 run run_agy_guard "$subcmd" list
    [ "$status" -eq 0 ]
    [ "$(cat "$STUB_LOG")" = "inner: $subcmd list" ]
    [ ! -s "$STUB_CURL_LOG" ]
  done
}

@test "prompt text containing a subcommand word does not falsely bypass" {
  WRAPPER_TEST_FORCE_TTY=1 run run_agy_guard "check mcp status"
  [ "$status" -eq 0 ]
  grep -q "^agentelegraph: launch --bin $stubs/fake-inner agy -- check mcp status$" "$STUB_LOG"
  grep -q "^env:AGY_WRAPPED=1$" "$STUB_LOG"
}

# ---------------------------------------------------------------------------
# /healthz liveness probe and offline/missing fallback
# ---------------------------------------------------------------------------

@test "online /healthz delegates to agentelegraph launch --bin <inner> agy -- <args>" {
  WRAPPER_TEST_FORCE_TTY=1 run run_agy_guard --model fast "hello world"
  [ "$status" -eq 0 ]
  grep -q "^curl: --silent --fail --max-time 0.3 http://127.0.0.1:7337/healthz$" "$STUB_CURL_LOG"
  grep -q "^agentelegraph: launch --bin $stubs/fake-inner agy -- --model fast hello world$" "$STUB_LOG"
  grep -q "^env:AGY_WRAPPED=1$" "$STUB_LOG"
}

@test "offline /healthz prints visible warning to stderr and falls through to inner layer" {
  export STUB_CURL_EXIT=7
  WRAPPER_TEST_FORCE_TTY=1 run run_agy_guard "hello"
  [ "$status" -eq 0 ]
  [[ $output == *"warning: agentelegraph broker unreachable"* ]]
  [[ $output == *"http://127.0.0.1:7337/healthz"* ]]
  [ "$(cat "$STUB_LOG")" = "inner: hello" ]
}

@test "missing agentelegraph on PATH prints visible warning and falls through to inner layer" {
  local clean_bin="$BATS_TEST_TMPDIR/no-agentelegraph-bin"
  mkdir -p "$clean_bin"
  ln -s "$(command -v bash)" "$clean_bin/bash"
  ln -s "$(command -v env)" "$clean_bin/env"
  PATH="$clean_bin" WRAPPER_TEST_FORCE_TTY=1 run run_agy_guard "hello"
  [ "$status" -eq 0 ]
  [[ $output == *"warning: agentelegraph not found on PATH"* ]]
  [ "$(cat "$STUB_LOG")" = "inner: hello" ]
}

# ---------------------------------------------------------------------------
# Loud < 3s fast-fail fallback guard & signal handling
# ---------------------------------------------------------------------------

@test "fast-fail non-zero exit (< 3s) prints loud warning and continues with unwrapped on Enter" {
  export STUB_AGENTELEGRAPH_EXIT=2
  run bash -c '
    export WRAPPER_CLI_NAME=agy WRAPPER_ENV_PREFIX=AGY
    export WRAPPER_UNWRAPPED_BIN="$1/fake-unwrapped" WRAPPER_INNER_BIN="$1/fake-inner"
    export WRAPPER_CURL_BIN="$1/curl" WRAPPER_FAST_FAIL_SECONDS=3
    export WRAPPER_TEST_FORCE_TTY=1 WRAPPER_TEST_PROMPT_STDIN=1
    printf "\n" | bash "$2" "my prompt"
  ' _ "$stubs" "$guard_script"
  [ "$status" -eq 0 ]
  [[ $output == *"WARNING: agy wrapper (agentelegraph launch) failed fast!"* ]]
  [[ $output == *"Exit code: 2"* ]]
  [[ $output == *"[Enter] continue with agy-unwrapped / [Ctrl-C] abort"* ]]
  grep -q "^agentelegraph: launch --bin $stubs/fake-inner agy -- my prompt$" "$STUB_LOG"
  grep -q "^unwrapped: my prompt$" "$STUB_LOG"
}

@test "fast-fail non-zero exit (< 3s) aborts without launching unwrapped on EOF" {
  export STUB_AGENTELEGRAPH_EXIT=2
  run bash -c '
    export WRAPPER_CLI_NAME=agy WRAPPER_ENV_PREFIX=AGY
    export WRAPPER_UNWRAPPED_BIN="$1/fake-unwrapped" WRAPPER_INNER_BIN="$1/fake-inner"
    export WRAPPER_CURL_BIN="$1/curl" WRAPPER_FAST_FAIL_SECONDS=3
    export WRAPPER_TEST_FORCE_TTY=1 WRAPPER_TEST_PROMPT_STDIN=1
    bash "$2" "my prompt" </dev/null
  ' _ "$stubs" "$guard_script"
  [ "$status" -eq 2 ]
  [[ $output == *"WARNING: agy wrapper (agentelegraph launch) failed fast!"* ]]
  ! grep -q "^unwrapped:" "$STUB_LOG"
}

@test "SIGINT (130) in < 3s does NOT trigger crash prompt" {
  export STUB_AGENTELEGRAPH_EXIT=130
  WRAPPER_TEST_FORCE_TTY=1 run run_agy_guard "hello"
  [ "$status" -eq 130 ]
  [[ $output != *"WARNING:"* ]]
  ! grep -q "^unwrapped:" "$STUB_LOG"
}

@test "SIGTERM (143) in < 3s does NOT trigger crash prompt" {
  export STUB_AGENTELEGRAPH_EXIT=143
  WRAPPER_TEST_FORCE_TTY=1 run run_agy_guard "hello"
  [ "$status" -eq 143 ]
  [[ $output != *"WARNING:"* ]]
  ! grep -q "^unwrapped:" "$STUB_LOG"
}

@test "non-zero exit at or beyond fast-fail threshold propagates exit code without prompt" {
  export STUB_AGENTELEGRAPH_EXIT=2
  TEST_FAST_FAIL_SECONDS=0 WRAPPER_TEST_FORCE_TTY=1 run run_agy_guard "hello"
  [ "$status" -eq 2 ]
  [[ $output != *"WARNING:"* ]]
  ! grep -q "^unwrapped:" "$STUB_LOG"
}

# ---------------------------------------------------------------------------
# Node 04: Parameterized guard for claude, codex, opencode
# ---------------------------------------------------------------------------

@test "claude guard respects CLAUDE_RAW, --output-format=json, mcp, and interactive launch" {
  run env CLAUDE_RAW=1 WRAPPER_TEST_FORCE_TTY=1 \
    WRAPPER_CLI_NAME=claude WRAPPER_ENV_PREFIX=CLAUDE \
    WRAPPER_UNWRAPPED_BIN="$stubs/fake-unwrapped" WRAPPER_INNER_BIN="$stubs/fake-inner" \
    WRAPPER_HEADLESS_FLAGS="--print -p --output-format --help -h --version -V -v" \
    WRAPPER_BYPASS_SUBCOMMANDS="mcp plugin auth doctor" \
    WRAPPER_CURL_BIN="$stubs/curl" \
    bash "$guard_script" --version
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB_LOG")" = "unwrapped: --version" ]

  : >"$STUB_LOG"
  run env WRAPPER_TEST_FORCE_TTY=1 \
    WRAPPER_CLI_NAME=claude WRAPPER_ENV_PREFIX=CLAUDE \
    WRAPPER_UNWRAPPED_BIN="$stubs/fake-unwrapped" WRAPPER_INNER_BIN="$stubs/fake-inner" \
    WRAPPER_HEADLESS_FLAGS="--print -p --output-format --help -h --version -V -v" \
    WRAPPER_BYPASS_SUBCOMMANDS="mcp plugin auth doctor" \
    WRAPPER_CURL_BIN="$stubs/curl" \
    bash "$guard_script" --output-format=json "hi"
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB_LOG")" = "inner: --output-format=json hi" ]

  : >"$STUB_LOG"
  run env WRAPPER_TEST_FORCE_TTY=1 \
    WRAPPER_CLI_NAME=claude WRAPPER_ENV_PREFIX=CLAUDE \
    WRAPPER_UNWRAPPED_BIN="$stubs/fake-unwrapped" WRAPPER_INNER_BIN="$stubs/fake-inner" \
    WRAPPER_HEADLESS_FLAGS="--print -p --output-format --help -h --version -V -v" \
    WRAPPER_BYPASS_SUBCOMMANDS="mcp plugin auth doctor" \
    WRAPPER_CURL_BIN="$stubs/curl" \
    bash "$guard_script" "interactive chat"
  [ "$status" -eq 0 ]
  grep -q "^agentelegraph: launch --bin $stubs/fake-inner claude -- interactive chat$" "$STUB_LOG"
  grep -q "^env:CLAUDE_WRAPPED=1$" "$STUB_LOG"
}

@test "codex guard bypasses exec/mcp/review and routes interactive chat with CODEX_WRAPPED=1" {
  for subcmd in exec mcp review; do
    : >"$STUB_LOG"
    run env WRAPPER_TEST_FORCE_TTY=1 \
      WRAPPER_CLI_NAME=codex WRAPPER_ENV_PREFIX=CODEX \
      WRAPPER_UNWRAPPED_BIN="$stubs/fake-unwrapped" WRAPPER_INNER_BIN="$stubs/fake-unwrapped" \
      WRAPPER_HEADLESS_FLAGS="--help -h --version -V -v" \
      WRAPPER_BYPASS_SUBCOMMANDS="exec mcp review login logout" \
      WRAPPER_CURL_BIN="$stubs/curl" \
      bash "$guard_script" "$subcmd" "arg"
    [ "$status" -eq 0 ]
    [ "$(cat "$STUB_LOG")" = "unwrapped: $subcmd arg" ]
  done

  : >"$STUB_LOG"
  run env WRAPPER_TEST_FORCE_TTY=1 \
    WRAPPER_CLI_NAME=codex WRAPPER_ENV_PREFIX=CODEX \
    WRAPPER_UNWRAPPED_BIN="$stubs/fake-unwrapped" WRAPPER_INNER_BIN="$stubs/fake-unwrapped" \
    WRAPPER_HEADLESS_FLAGS="--help -h --version -V -v" \
    WRAPPER_BYPASS_SUBCOMMANDS="exec mcp review login logout" \
    WRAPPER_CURL_BIN="$stubs/curl" \
    bash "$guard_script" "chat"
  [ "$status" -eq 0 ]
  grep -q "^agentelegraph: launch --bin $stubs/fake-unwrapped codex -- chat$" "$STUB_LOG"
  grep -q "^env:CODEX_WRAPPED=1$" "$STUB_LOG"
}

@test "opencode guard bypasses run/serve/acp and routes interactive chat with OPENCODE_WRAPPED=1" {
  for subcmd in run serve acp; do
    : >"$STUB_LOG"
    run env WRAPPER_TEST_FORCE_TTY=1 \
      WRAPPER_CLI_NAME=opencode WRAPPER_ENV_PREFIX=OPENCODE \
      WRAPPER_UNWRAPPED_BIN="$stubs/fake-unwrapped" WRAPPER_INNER_BIN="$stubs/fake-unwrapped" \
      WRAPPER_HEADLESS_FLAGS="--help -h --version -V -v" \
      WRAPPER_BYPASS_SUBCOMMANDS="run serve acp auth models" \
      WRAPPER_CURL_BIN="$stubs/curl" \
      bash "$guard_script" "$subcmd"
    [ "$status" -eq 0 ]
    [ "$(cat "$STUB_LOG")" = "unwrapped: $subcmd" ]
  done

  : >"$STUB_LOG"
  run env WRAPPER_TEST_FORCE_TTY=1 \
    WRAPPER_CLI_NAME=opencode WRAPPER_ENV_PREFIX=OPENCODE \
    WRAPPER_UNWRAPPED_BIN="$stubs/fake-unwrapped" WRAPPER_INNER_BIN="$stubs/fake-unwrapped" \
    WRAPPER_HEADLESS_FLAGS="--help -h --version -V -v" \
    WRAPPER_BYPASS_SUBCOMMANDS="run serve acp auth models" \
    WRAPPER_CURL_BIN="$stubs/curl" \
    bash "$guard_script"
  [ "$status" -eq 0 ]
  grep -q "^agentelegraph: launch --bin $stubs/fake-unwrapped opencode --$" "$STUB_LOG"
  grep -q "^env:OPENCODE_WRAPPED=1$" "$STUB_LOG"
}

# ---------------------------------------------------------------------------
# Node 02: agy-env inner layer & unwrapped-shim
# ---------------------------------------------------------------------------

@test "agy-env discovers .agents/skills symlinks, writes skills.json, updates exclude, and uses devshell exec" {
  local work="$BATS_TEST_TMPDIR/repo"
  local store_skills="$BATS_TEST_TMPDIR/fake-store/share/skills"
  mkdir -p "$work/.agents/skills" "$store_skills/demo-skill"
  printf '# Demo skill\n' >"$store_skills/demo-skill/SKILL.md"
  ln -s "$store_skills/demo-skill" "$work/.agents/skills/demo-skill"
  git -C "$work" init -q

  export STUB_PRINT_ENV=1
  run bash -c '
    cd "$1"
    AGY_TARGET_BIN="$2/fake-unwrapped" bash "$3" --model fast
  ' _ "$work" "$stubs" "$agy_env_script"
  [ "$status" -eq 0 ]

  [ -f "$work/.agents/skills.json" ]
  grep -q "$store_skills" "$work/.agents/skills.json"
  grep -qx '/.agents/skills.json' "$work/.git/info/exclude"
  grep -q '^devshell-exec$' "$STUB_LOG"
  grep -q "^unwrapped: --add-dir $store_skills --model fast$" "$STUB_LOG"
  if [ "$(uname -s)" = "Darwin" ] && [ -x /bin/zsh ]; then
    grep -q '^SHELL=/bin/zsh$' "$STUB_LOG"
    grep -q 'agy-system-zsh-' "$STUB_LOG"
  fi
}

@test "agy-env prepends Nix profile dirs ahead of /usr/bin without duplicating entries" {
  local work="$BATS_TEST_TMPDIR/path-hygiene-repo"
  local bash_bin
  bash_bin=$(command -v bash)
  mkdir -p "$work"

  local expected_prefix="/etc/profiles/per-user/testuser/bin:/run/current-system/sw/bin:/nix/var/nix/profiles/default/bin"
  export STUB_PRINT_ENV=1

  # /usr/bin ahead of existing Nix profile dirs + duplicate entries + custom entry
  run env -i HOME="$HOME" USER="testuser" TMPDIR="${TMPDIR:-/tmp}" \
    PATH="/usr/bin:/etc/profiles/per-user/testuser/bin:/bin:/run/current-system/sw/bin:/usr/bin:/custom/bin:$PATH" \
    STUB_LOG="$STUB_LOG" STUB_PRINT_ENV=1 \
    AGY_TARGET_BIN="$stubs/fake-unwrapped" \
    "$bash_bin" -c 'cd "$1" && exec "$2" "$3" --version' _ "$work" "$bash_bin" "$agy_env_script"
  [ "$status" -eq 0 ]

  local got_path
  got_path=$(sed -n 's/^PATH=//p' "$STUB_LOG" | tail -n 1)
  [ -n "$got_path" ]

  # Exact Nix profile prefix is present and precedes /usr/bin
  [[ $got_path == *"$expected_prefix"* ]]
  local before_usr_bin="${got_path%%/usr/bin*}"
  [[ $before_usr_bin == *"$expected_prefix"* ]]

  # Existing non-duplicate entries are preserved
  [[ ":$got_path:" == *":/custom/bin:"* ]]
  [[ ":$got_path:" == *":/bin:"* ]]

  # No duplicate PATH entries anywhere
  local dupes
  dupes=$(printf '%s\n' "$got_path" | tr ':' '\n' | sort | uniq -d)
  [ -z "$dupes" ]
}

@test "unwrapped-shim prefers pinned default path and falls back to PATH skipping sibling" {
  run env WRAPPER_CLI_NAME=agy WRAPPER_UNWRAPPED_DEFAULT="$stubs/fake-unwrapped" \
    bash "$unwrapped_script" --version
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB_LOG")" = "unwrapped: --version" ]

  : >"$STUB_LOG"
  local fake_bin="$BATS_TEST_TMPDIR/fallback-bin"
  mkdir -p "$fake_bin"
  ln -s "$stubs/fake-unwrapped" "$fake_bin/agy"
  run env PATH="$fake_bin:$PATH" WRAPPER_CLI_NAME=agy WRAPPER_UNWRAPPED_DEFAULT="/nonexistent/path/agy" \
    bash "$unwrapped_script" --help
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB_LOG")" = "unwrapped: --help" ]
}

# ---------------------------------------------------------------------------
# Built Nix packages smoke test (enabled when *_PKG env vars are passed)
# ---------------------------------------------------------------------------

@test "built Nix packages expose both <cli> and <cli>-unwrapped executables" {
  [ -n "${AGY_PKG:-}" ] || skip "AGY_PKG not set"
  [ -x "$AGY_PKG/bin/agy" ]
  [ -x "$AGY_PKG/bin/agy-unwrapped" ]
  [ -x "$CLAUDE_PKG/bin/claude" ]
  [ -x "$CLAUDE_PKG/bin/claude-unwrapped" ]
  [ -x "$CODEX_PKG/bin/codex" ]
  [ -x "$CODEX_PKG/bin/codex-unwrapped" ]
  [ -x "$OPENCODE_PKG/bin/opencode" ]
  [ -x "$OPENCODE_PKG/bin/opencode-unwrapped" ]
}

@test "built agy package prepends Nix profile dirs ahead of /usr/bin with no duplicate PATH entries" {
  [ -n "${AGY_PKG:-}" ] || skip "AGY_PKG not set"

  local expected_prefix="/etc/profiles/per-user/testuser/bin:/run/current-system/sw/bin:/nix/var/nix/profiles/default/bin"
  run env USER="testuser" STUB_LOG="$STUB_LOG" STUB_PRINT_ENV=1 \
    WRAPPER_TEST_FORCE_TTY=0 \
    WRAPPER_TEST_UNWRAPPED_BIN="$stubs/fake-unwrapped" \
    PATH="/usr/bin:/bin:/run/current-system/sw/bin:/usr/bin" \
    "$AGY_PKG/bin/agy" --version
  [ "$status" -eq 0 ]

  local got_path
  got_path=$(sed -n 's/^PATH=//p' "$STUB_LOG" | tail -n 1)
  [ -n "$got_path" ]
  [[ $got_path == *"$expected_prefix"* ]]
  local before_usr_bin="${got_path%%/usr/bin*}"
  [[ $before_usr_bin == *"$expected_prefix"* ]]

  local dupes
  dupes=$(printf '%s\n' "$got_path" | tr ':' '\n' | sort | uniq -d)
  [ -z "$dupes" ]
}

@test "built agy package bypasses agentelegraph launch for --remote-agent on interactive TTY" {
  [ -n "${AGY_PKG:-}" ] || skip "AGY_PKG not set"

  run env STUB_LOG="$STUB_LOG" STUB_CURL_LOG="$STUB_CURL_LOG" \
    WRAPPER_TEST_FORCE_TTY=1 \
    WRAPPER_TEST_UNWRAPPED_BIN="$stubs/fake-unwrapped" \
    "$AGY_PKG/bin/agy" --remote-agent
  [ "$status" -eq 0 ]
  grep -q '^unwrapped: .*--remote-agent$' "$STUB_LOG"
  ! grep -q '^agentelegraph:' "$STUB_LOG"
  [ ! -s "$STUB_CURL_LOG" ]
}
