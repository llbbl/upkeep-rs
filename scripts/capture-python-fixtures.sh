#!/usr/bin/env bash
# Refreshes the living uv and Poetry fixtures under tests/fixtures/<tool>/living.
# Needs uv, Poetry, jq and the network. It writes files and never commits.
set -euo pipefail

usage() {
  printf 'usage: %s [uv|poetry|all]\n' "$0" >&2
  exit 2
}

TOOL=${1:-all}
case "$TOOL" in
  uv | poetry | all) ;;
  *) usage ;;
esac

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd -- "$SCRIPT_DIR/.." && pwd)
FIXTURES="$REPO_ROOT/tests/fixtures"
TEMP_ROOT=${TMPDIR:-/tmp}
TEMP_ROOT=${TEMP_ROOT%/}
CAPTURE_TMP=$(mktemp -d "$TEMP_ROOT/cargo-upkeep-python-fixtures.XXXXXX")

cleanup() {
  case "$CAPTURE_TMP" in
    "$TEMP_ROOT"/cargo-upkeep-python-fixtures.*)
      if [[ -d "$CAPTURE_TMP" ]]; then
        rm -rf -- "$CAPTURE_TMP"
      fi
      ;;
    *)
      printf 'refusing to remove unexpected capture path: %s\n' "$CAPTURE_TMP" >&2
      ;;
  esac
}
trap cleanup EXIT

# uv prints canonical paths, so the rewrite must match /private/var rather than /var on macOS.
WORK=$(cd -- "$CAPTURE_TMP" && pwd -P)

# Captured paths are rewritten in keys as well as values, because uv uses them in node ids.
# `$from` is a jq variable, so the single quotes are intended.
# shellcheck disable=SC2016
REWRITE='def rewrite: split($from) | join("/workspace");
  walk(if type == "object" then with_entries(.key |= rewrite)
       elif type == "string" then rewrite else . end)'

fail() {
  printf 'capture-python-fixtures: %s\n' "$1" >&2
  exit 1
}

require() {
  command -v "$1" >/dev/null 2>&1 || fail "$1 is not installed"
}

# Real manifest names exist only under $WORK, never in the repository tree.
stage_living() {
  local tool=$1
  cp -R "$FIXTURES/$tool/living" "$WORK/$tool"
  find "$WORK/$tool" -type f -name '*.fixture' | while IFS= read -r file; do
    mv -- "$file" "${file%.fixture}"
  done
}

check_paths() {
  local file=$1
  if grep -qF -e "$WORK" -e "$HOME" -e "${CAPTURE_TMP##*/}" "$file"; then
    fail "$file still contains a local path"
  fi
}

write_versions() {
  local tool=$1 version=$2
  {
    printf 'tool: %s\n' "$version"
    printf 'platform: %s\n' "$(uname -sm)"
    printf 'captured: %s\n' "$(date -u +%Y-%m-%d)"
  } >"$WORK/out/$tool/VERSIONS"
}

# Copies a tool's captures back only after every project in it succeeded.
publish() {
  local tool=$1 lock=$2 project name
  for project in "$WORK/out/$tool"/*/; do
    name=$(basename -- "$project")
    cp -- "$project"/*.json "$FIXTURES/$tool/living/$name/"
    cp -- "$project/$lock" "$FIXTURES/$tool/living/$name/$lock.fixture"
  done
  cp -- "$WORK/out/$tool/VERSIONS" "$FIXTURES/$tool/living/VERSIONS"
  printf '%s fixtures written to %s\n' "$tool" "$FIXTURES/$tool/living"
}

capture_uv() {
  require uv
  stage_living uv
  local project name out status
  for project in "$WORK/uv"/*/; do
    project=${project%/}
    name=$(basename -- "$project")
    # A path dependency of `sources`, not a project of its own.
    [[ "$name" == localpkg ]] && continue
    out="$WORK/out/uv/$name"
    mkdir -p "$out"

    if [[ "$name" == current ]]; then
      (cd "$project" && uv lock --upgrade --quiet)
    else
      # A no-op when the lock already satisfies the manifest; `--frozen` below
      # would otherwise accept a lock that an edited manifest has outgrown.
      (cd "$project" && uv lock --quiet)
    fi

    (cd "$project" && uv tree --outdated --frozen --all-groups --no-offline --format json) >"$out/tree.raw" 2>"$out/tree.err" ||
      { cat "$out/tree.err" >&2; fail "uv tree failed in $name"; }
    jq -e --arg from "$WORK/uv" "$REWRITE | del(.resolution[].wheels)" "$out/tree.raw" >"$out/tree-outdated.json" ||
      fail "uv tree printed no usable JSON in $name"

    # `uv audit` exits 1 when it finds vulnerabilities, which is a successful run.
    status=0
    (cd "$project" && uv audit --frozen --output-format json) >"$out/audit.raw" 2>"$out/audit.err" || status=$?
    if [[ $status -gt 1 ]]; then
      cat "$out/audit.err" >&2
      fail "uv audit exited $status in $name"
    fi
    jq -e --arg from "$WORK/uv" "$REWRITE | del(.vulnerabilities[].description)" "$out/audit.raw" >"$out/audit.json" ||
      fail "uv audit printed no usable JSON in $name"

    rm -f -- "$out"/*.raw "$out"/*.err
    cp -- "$project/uv.lock" "$out/uv.lock"
    check_paths "$out/uv.lock"
    check_paths "$out/tree-outdated.json"
    check_paths "$out/audit.json"

    if [[ "$name" == current ]]; then
      local behind
      behind=$(jq '[.resolution[] | select(.kind == "package" and .latest_version != null
        and .latest_version != .version)] | length' "$out/tree-outdated.json")
      [[ "$behind" == 0 ]] || fail "uv current reports $behind outdated packages after re-locking"
    fi
  done
  write_versions uv "$(uv --version)"
  publish uv uv.lock
}

capture_poetry() {
  require poetry
  stage_living poetry
  # The adapter's own environment: inspecting a project must not create a virtualenv.
  export POETRY_VIRTUALENVS_CREATE=false
  local project name out
  for project in "$WORK/poetry"/*/; do
    project=${project%/}
    name=$(basename -- "$project")
    [[ "$name" == localpkg ]] && continue
    out="$WORK/out/poetry/$name"
    mkdir -p "$out"

    if [[ "$name" == current ]]; then
      (cd "$project" && poetry update --lock --quiet)
    else
      # A no-op when the lock is current; `poetry show` accepts a stale lock that
      # still satisfies an edited manifest.
      (cd "$project" && poetry lock --quiet)
    fi

    (cd "$project" && poetry show --latest --format json) >"$out/all.raw" 2>"$out/all.err" ||
      { cat "$out/all.err" >&2; fail "poetry show failed in $name"; }
    (cd "$project" && poetry show --latest --top-level --format json) >"$out/top.raw" 2>"$out/top.err" ||
      { cat "$out/top.err" >&2; fail "poetry show --top-level failed in $name"; }
    jq -e --arg from "$WORK/poetry" "$REWRITE" "$out/all.raw" >"$out/show-latest.json" ||
      fail "poetry show printed no usable JSON in $name"
    jq -e --arg from "$WORK/poetry" "$REWRITE" "$out/top.raw" >"$out/show-latest-top-level.json" ||
      fail "poetry show --top-level printed no usable JSON in $name"

    rm -f -- "$out"/*.raw "$out"/*.err
    cp -- "$project/poetry.lock" "$out/poetry.lock"
    check_paths "$out/poetry.lock"
    check_paths "$out/show-latest.json"
    check_paths "$out/show-latest-top-level.json"

    if [[ "$name" == current ]]; then
      local behind
      behind=$(jq '[.[] | select(.latest_version != null and .latest_version != .version)] | length' \
        "$out/show-latest.json")
      [[ "$behind" == 0 ]] || fail "poetry current reports $behind outdated packages after re-locking"
    fi
  done
  write_versions poetry "$(poetry --version)"
  publish poetry poetry.lock
}

require jq
case "$TOOL" in
  uv) capture_uv ;;
  poetry) capture_poetry ;;
  all)
    require uv
    require poetry
    capture_uv
    capture_poetry
    ;;
esac
