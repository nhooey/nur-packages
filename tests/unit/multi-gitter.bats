#!/usr/bin/env bats
# Unit tests for pkgs/multi-gitter/multi-gitter-wrapper.sh, with multi-gitter
# replaced by ../stubs/multi-gitter/multi-gitter (which logs each call to $STUB_LOG).
# MG_SCRIPT names the wrapper under test; it defaults to the source file.

setup() {
  here=$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)
  script=${MG_SCRIPT:-$here/../../pkgs/multi-gitter/multi-gitter-wrapper.sh}
  export MULTI_GITTER_BIN=$here/../stubs/multi-gitter/multi-gitter
  export STUB_LOG=$BATS_TEST_TMPDIR/log
  : >"$STUB_LOG"
}

@test "run enforces safe flags in --dry-run mode" {
  run bash "$script" run --dry-run -R owner/repo ./sweep.sh
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB_LOG")" = "run --git-type cmd --ssh-auth --fetch-depth 0 --concurrent 2 --manual-commit --push-only --dry-run -R owner/repo ./sweep.sh" ]
}

@test "print enforces git and concurrency flags without run-only flags" {
  run bash "$script" print -R owner/repo ./inspect.sh
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB_LOG")" = "print --git-type cmd --ssh-auth --fetch-depth 0 --concurrent 2 -R owner/repo ./inspect.sh" ]
}

@test "rejects --git-type go-git and --git-type=go-git" {
  run bash "$script" run --git-type go-git --dry-run ./sweep.sh
  [ "$status" -eq 2 ]
  [[ $output == *"unsafe --git-type 'go-git'"* ]]
  [ ! -s "$STUB_LOG" ]

  run bash "$script" run --git-type=go-git --dry-run ./sweep.sh
  [ "$status" -eq 2 ]
  [[ $output == *"unsafe --git-type 'go-git'"* ]]
  [ ! -s "$STUB_LOG" ]
}

@test "rejects --git-type go and --git-type=go" {
  run bash "$script" run --git-type go --dry-run ./sweep.sh
  [ "$status" -eq 2 ]
  [[ $output == *"unsafe --git-type 'go'"* ]]
  [ ! -s "$STUB_LOG" ]

  run bash "$script" run --git-type=go --dry-run ./sweep.sh
  [ "$status" -eq 2 ]
  [[ $output == *"unsafe --git-type 'go'"* ]]
  [ ! -s "$STUB_LOG" ]
}

@test "rejects --git-type with missing value" {
  run bash "$script" run --git-type
  [ "$status" -eq 2 ]
  [[ $output == *"--git-type requires a value"* ]]
  [ ! -s "$STUB_LOG" ]
}

@test "allows explicit --git-type cmd" {
  run bash "$script" run --git-type cmd --dry-run ./sweep.sh
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB_LOG")" = "run --git-type cmd --ssh-auth --fetch-depth 0 --concurrent 2 --manual-commit --push-only --git-type cmd --dry-run ./sweep.sh" ]
}

@test "rejects --no-verify" {
  run bash "$script" run --no-verify --dry-run ./sweep.sh
  [ "$status" -eq 2 ]
  [[ $output == *"unsafe flag '--no-verify'"* ]]
  [ ! -s "$STUB_LOG" ]

  run bash "$script" run --no-verify=true --dry-run ./sweep.sh
  [ "$status" -eq 2 ]
  [[ $output == *"unsafe flag '--no-verify=true'"* ]]
  [ ! -s "$STUB_LOG" ]
}

@test "rejects --force and -f" {
  run bash "$script" run --force --dry-run ./sweep.sh
  [ "$status" -eq 2 ]
  [[ $output == *"unsafe flag '--force'"* ]]
  [ ! -s "$STUB_LOG" ]

  run bash "$script" run -f --dry-run ./sweep.sh
  [ "$status" -eq 2 ]
  [[ $output == *"unsafe flag '-f'"* ]]
  [ ! -s "$STUB_LOG" ]

  run bash "$script" run -f=1 --dry-run ./sweep.sh
  [ "$status" -eq 2 ]
  [[ $output == *"unsafe flag '-f=1'"* ]]
  [ ! -s "$STUB_LOG" ]
}

@test "rejects non-zero --fetch-depth and allows --fetch-depth 0" {
  run bash "$script" run --fetch-depth 1 --dry-run ./sweep.sh
  [ "$status" -eq 2 ]
  [[ $output == *"unsafe --fetch-depth '1'"* ]]
  [ ! -s "$STUB_LOG" ]

  run bash "$script" run --fetch-depth=5 --dry-run ./sweep.sh
  [ "$status" -eq 2 ]
  [[ $output == *"unsafe --fetch-depth '5'"* ]]
  [ ! -s "$STUB_LOG" ]

  run bash "$script" run --fetch-depth 0 --dry-run ./sweep.sh
  [ "$status" -eq 0 ]
}

@test "enforces --concurrent cap of 2" {
  run bash "$script" run --concurrent 3 --dry-run ./sweep.sh
  [ "$status" -eq 2 ]
  [[ $output == *"exceeds allowed cap of 2"* ]]
  [ ! -s "$STUB_LOG" ]

  run bash "$script" run -C 4 --dry-run ./sweep.sh
  [ "$status" -eq 2 ]
  [[ $output == *"exceeds allowed cap of 2"* ]]
  [ ! -s "$STUB_LOG" ]

  run bash "$script" run --concurrent 0 --dry-run ./sweep.sh
  [ "$status" -eq 2 ]
  [ ! -s "$STUB_LOG" ]

  run bash "$script" run --concurrent 1 --dry-run ./sweep.sh
  [ "$status" -eq 0 ]
}

@test "rejects --conflict-strategy replace and allows skip" {
  run bash "$script" run --conflict-strategy replace --dry-run ./sweep.sh
  [ "$status" -eq 2 ]
  [[ $output == *"unsafe --conflict-strategy 'replace'"* ]]
  [ ! -s "$STUB_LOG" ]

  run bash "$script" run --conflict-strategy=replace --dry-run ./sweep.sh
  [ "$status" -eq 2 ]
  [ ! -s "$STUB_LOG" ]

  run bash "$script" run --conflict-strategy skip --dry-run ./sweep.sh
  [ "$status" -eq 0 ]
}

@test "rejects --skip-pr, --fork, and --pr-auto-merge" {
  run bash "$script" run --skip-pr --dry-run ./sweep.sh
  [ "$status" -eq 2 ]
  [[ $output == *"unsafe flag '--skip-pr'"* ]]
  [ ! -s "$STUB_LOG" ]

  run bash "$script" run --fork --dry-run ./sweep.sh
  [ "$status" -eq 2 ]
  [[ $output == *"incompatible with enforced '--push-only'"* ]]
  [ ! -s "$STUB_LOG" ]

  run bash "$script" run --pr-auto-merge --dry-run ./sweep.sh
  [ "$status" -eq 2 ]
  [[ $output == *"unsafe flag '--pr-auto-merge'"* ]]
  [ ! -s "$STUB_LOG" ]
}

@test "rejects disabling enforced boolean flags" {
  run bash "$script" run --ssh-auth=false --dry-run ./sweep.sh
  [ "$status" -eq 2 ]
  [[ $output == *"cannot disable enforced flag '--ssh-auth'"* ]]
  [ ! -s "$STUB_LOG" ]

  run bash "$script" run --manual-commit=false --dry-run ./sweep.sh
  [ "$status" -eq 2 ]
  [[ $output == *"cannot disable enforced flag '--manual-commit'"* ]]
  [ ! -s "$STUB_LOG" ]

  run bash "$script" run --push-only=0 --dry-run ./sweep.sh
  [ "$status" -eq 2 ]
  [[ $output == *"cannot disable enforced flag '--push-only'"* ]]
  [ ! -s "$STUB_LOG" ]
}

@test "stops flag validation after --" {
  run bash "$script" run --dry-run -- ./sweep.sh --force
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB_LOG")" = "run --git-type cmd --ssh-auth --fetch-depth 0 --concurrent 2 --manual-commit --push-only --dry-run -- ./sweep.sh --force" ]
}

@test "passes version and help through without injecting enforced flags" {
  run bash "$script" version
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB_LOG")" = "version" ]

  : >"$STUB_LOG"
  run bash "$script" run --help
  [ "$status" -eq 0 ]
  [ "$(cat "$STUB_LOG")" = "run --help" ]
}

@test "propagates exit status from multi-gitter" {
  export STUB_STATUS=9
  run bash "$script" run --dry-run ./sweep.sh
  [ "$status" -eq 9 ]
}
