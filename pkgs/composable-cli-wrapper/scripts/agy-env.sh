#!/usr/bin/env bash
# agy-env.sh — deterministic inner wrapper layer for Antigravity CLI (`agy`).
#
# Preserves:
#   1. Nix-store project skills discovery: scans `<root>/.agents/skills/*`
#      symlinks whose targets contain SKILL.md, writes `<root>/.agents/skills.json`
#      atomically (unless git-tracked or unchanged), ensures `/.agents/skills.json`
#      is listed in `<git-common-dir>/info/exclude` outside marked blocks, and
#      prepends `--add-dir <folder>` for each discovered skills parent directory.
#   2. Nix profile PATH hygiene: prepends `/etc/profiles/per-user/$USER/bin`,
#      `/run/current-system/sw/bin`, and `/nix/var/nix/profiles/default/bin`
#      ahead of system defaults on PATH while preserving existing entries
#      without duplicating them.
#   3. macOS Seatbelt zsh shim: sets SHELL=/bin/zsh and prepends a per-user
#      temporary directory containing only `zsh -> /bin/zsh` to PATH after
#      devshell activation, leaving bash and Nix coreutils unshadowed.
#   4. Dev-shell activation via `nix-devshell-cached-exports --exec --` when
#      available on PATH and advertising `--exec` in `--help`.
#   5. Explicit downstream target via AGY_TARGET_BIN (pinned to agy-unwrapped
#      by the Nix package), with non-self PATH lookup as fallback.
#
# Packaged via pkgs.writeShellApplication.

set -euo pipefail

SKILLS_JSON_LINE=/.agents/skills.json

die() {
  printf 'agy-env: %s\n' "$1" >&2
  exit 1
}

resolve_fallback_agy() {
  local self dir candidate seen_self=0 fallback=""
  local -a dirs
  self=$(realpath "${BASH_SOURCE[0]}")
  IFS=: read -r -a dirs <<<"${PATH:-}"
  for dir in "${dirs[@]}"; do
    [ -n "$dir" ] || continue
    candidate="$dir/agy"
    [ -x "$candidate" ] && [ ! -d "$candidate" ] || continue
    if [ "$(realpath "$candidate")" = "$self" ]; then
      seen_self=1
      continue
    fi
    if [ "$seen_self" = 1 ]; then
      printf '%s\n' "$candidate"
      return 0
    fi
    [ -z "$fallback" ] && fallback="$candidate"
  done
  if [ "$seen_self" = 0 ] && [ -n "$fallback" ]; then
    printf '%s\n' "$fallback"
    return 0
  fi
  return 1
}

in_exclude() {
  local file=$1 want=$2 line in_block=0
  [ -f "$file" ] || return 1
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
    "# "*": begin"*) in_block=1 ;;
    "# "*": end") in_block=0 ;;
    *)
      [ "$in_block" = 0 ] && [ "$line" = "$want" ] && return 0
      ;;
    esac
  done <"$file"
  return 1
}

ensure_excluded() {
  local root=$1 common exclude
  common=$(git -C "$root" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return 0
  [ -n "$common" ] || return 0
  exclude="$common/info/exclude"
  in_exclude "$exclude" "$SKILLS_JSON_LINE" && return 0
  mkdir -p "$common/info"
  if [ -s "$exclude" ] && [ -n "$(tail -c 1 "$exclude")" ]; then
    printf '\n' >>"$exclude"
  fi
  printf '%s\n' "$SKILLS_JSON_LINE" >>"$exclude"
}

write_skills_json() {
  local root=$1 file tmp
  shift
  file="$root/.agents/skills.json"
  if git -C "$root" ls-files --error-unmatch -- .agents/skills.json >/dev/null 2>&1; then
    return 0
  fi
  tmp=$(mktemp "$root/.agents/.skills.json.XXXXXX")
  jq -n '{entries: ($ARGS.positional | map({path: .}))}' --args "$@" >"$tmp"
  if [ -f "$file" ] && cmp -s "$tmp" "$file"; then
    rm -f "$tmp"
    return 0
  fi
  chmod u=rw,go=r "$tmp"
  mv -f "$tmp" "$file"
}

darwin_zsh_shim_dir() {
  local base dir
  base=${TMPDIR:-$(getconf DARWIN_USER_TEMP_DIR 2>/dev/null || printf '/tmp')}
  dir="${base%/}/agy-system-zsh-$(id -u)"
  mkdir -p "$dir"
  chmod u=rwx,go= "$dir"
  ln -sfn /bin/zsh "$dir/zsh"
  printf '%s\n' "$dir"
}

prepend_nix_profile_paths() {
  local exclude_dir=${1:-}
  local user_name dir joined seen=":"
  local -a prefix=() existing=() result=()

  user_name=${USER:-$(id -un 2>/dev/null || true)}
  if [ -n "$user_name" ]; then
    prefix+=("/etc/profiles/per-user/$user_name/bin")
  fi
  prefix+=(
    "/run/current-system/sw/bin"
    "/nix/var/nix/profiles/default/bin"
  )

  IFS=: read -r -a existing <<<"${PATH:-}"
  for dir in "${prefix[@]}" ${existing[@]+"${existing[@]}"}; do
    [ -n "$dir" ] || continue
    if [ -n "$exclude_dir" ] && [ "$dir" = "$exclude_dir" ]; then
      continue
    fi
    case "$seen" in
    *":$dir:"*) continue ;;
    esac
    seen="${seen}${dir}:"
    result+=("$dir")
  done

  joined=$(
    IFS=:
    printf '%s' "${result[*]}"
  )
  PATH="$joined"
  export PATH
}

main() {
  local target_bin root skills_dir link target parent
  local -a folders=()

  target_bin=${AGY_TARGET_BIN:-}
  unset AGY_TARGET_BIN

  root=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
  skills_dir="$root/.agents/skills"

  if [ -d "$skills_dir" ]; then
    for link in "$skills_dir"/*; do
      [ -L "$link" ] || continue
      target=$(realpath "$link" 2>/dev/null) || continue
      [ -f "$target/SKILL.md" ] || continue
      parent=$(dirname "$target")
      folders+=("$parent")
    done
  fi

  if [ "${#folders[@]}" -gt 0 ]; then
    mapfile -t folders < <(printf '%s\n' "${folders[@]}" | LC_ALL=C sort -u)
    write_skills_json "$root" "${folders[@]}"
    ensure_excluded "$root"
  fi

  local agy help_text zsh_shim_dir="" devshell_bin="" folder
  local -a flags=() cmd=()
  if [ -n "$target_bin" ] && [ -x "$target_bin" ] && [ ! -d "$target_bin" ]; then
    agy="$target_bin"
  else
    agy=$(resolve_fallback_agy) || die "no target agy executable found"
  fi

  devshell_bin=$(command -v nix-devshell-cached-exports 2>/dev/null || true)

  for folder in "${folders[@]}"; do
    flags+=(--add-dir "$folder")
  done
  cmd=("$agy" "${flags[@]}" "$@")

  if [ "$(uname -s)" = "Darwin" ] && [ -x /bin/zsh ]; then
    zsh_shim_dir=$(darwin_zsh_shim_dir)
    # shellcheck disable=SC2016 # Evaluated by /bin/sh -c after devshell PATH setup.
    cmd=(
      /bin/sh -c
      'case "$PATH" in "$1:"*) ;; *) PATH="$1:$PATH" ;; esac; export SHELL=/bin/zsh PATH; shift; exec "$@"'
      _ "$zsh_shim_dir" "${cmd[@]}"
    )
  fi

  prepend_nix_profile_paths "$zsh_shim_dir"

  if [ -z "$devshell_bin" ]; then
    devshell_bin=$(command -v nix-devshell-cached-exports 2>/dev/null || true)
  fi

  if [ -n "$devshell_bin" ] &&
    help_text=$("$devshell_bin" --help 2>/dev/null) &&
    [[ $help_text == *"--exec"* ]]; then
    exec "$devshell_bin" --exec -- "${cmd[@]}"
  fi

  exec "${cmd[@]}"
}

main "$@"
