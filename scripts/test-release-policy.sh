#!/usr/bin/env bash
set -euo pipefail

EXPECTED_GIT_CLIFF="git-cliff 2.14.2"
ACTUAL_GIT_CLIFF=$(git cliff --version)
if [[ "$ACTUAL_GIT_CLIFF" != "$EXPECTED_GIT_CLIFF" ]]; then
  printf 'expected %s, found %s\n' "$EXPECTED_GIT_CLIFF" "$ACTUAL_GIT_CLIFF" >&2
  exit 1
fi

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
TEMP_ROOT=${TMPDIR:-/tmp}
TEMP_ROOT=${TEMP_ROOT%/}
POLICY_TMP=$(mktemp -d "$TEMP_ROOT/cargo-upkeep-release-policy.XXXXXX")

cleanup() {
  case "$POLICY_TMP" in
    "$TEMP_ROOT"/cargo-upkeep-release-policy.*)
      if [[ -d "$POLICY_TMP" ]]; then
        rm -rf -- "$POLICY_TMP"
      fi
      ;;
    *)
      printf 'refusing to remove unexpected test path: %s\n' "$POLICY_TMP" >&2
      ;;
  esac
}
trap cleanup EXIT

# Version computation must stay offline. git's own trace records the arguments
# of every git-cliff call for the check at the end; a wrapper on PATH would loop
# when git-cliff is itself a version-manager shim.
GIT_TRACE_LOG="$POLICY_TMP/git-trace"
export GIT_TRACE="$GIT_TRACE_LOG"

repo=""

git_in() {
  git -C "$repo" -c user.name="Release Policy Test" \
    -c user.email="release-policy@example.invalid" "$@"
}

# start NAME VERSION: a repository whose manifest and newest tag are VERSION.
start() {
  repo="$POLICY_TMP/$1"
  git init --quiet --initial-branch=main "$repo"
  printf '[package]\nname = "fixture"\nversion = "%s"\n' "$2" > "$repo/Cargo.toml"
  git_in add Cargo.toml
  git_in commit --quiet -m "chore: establish baseline"
  git_in tag "v$2"
}

# commit SUBJECT [BODY]
commit() {
  if [[ $# -gt 1 ]]; then
    git_in commit --quiet --allow-empty -m "$1" -m "$2"
  else
    git_in commit --quiet --allow-empty -m "$1"
  fi
}

run_script() {
  local status=0
  (cd "$repo" && "$BASH" "$SCRIPT_DIR/next-version.sh") > "$repo.out" 2> "$repo.err" || status=$?
  printf '%s' "$status"
}

# expect_version NAME VERSION: exit 0 and exactly VERSION on stdout.
expect_version() {
  local status
  status=$(run_script)
  if [[ "$status" != "0" || "$(<"$repo.out")" != "$2" ]]; then
    printf 'FAIL %s: expected %s, found exit %s stdout [%s]\n' "$1" "$2" "$status" "$(<"$repo.out")" >&2
    cat "$repo.err" >&2
    exit 1
  fi
  printf 'PASS %s -> %s\n' "$1" "$2"
}

# expect_failure NAME MESSAGE: exit 1, nothing on stdout, MESSAGE as the last stderr line.
expect_failure() {
  local status last
  status=$(run_script)
  last=$(sed -n '$p' "$repo.err")
  if [[ "$status" != "1" || -s "$repo.out" || "$last" != "next-version: $2" ]]; then
    printf 'FAIL %s: expected exit 1 with [%s], found exit %s stdout [%s] stderr [%s]\n' \
      "$1" "$2" "$status" "$(<"$repo.out")" "$last" >&2
    exit 1
  fi
  printf 'PASS %s -> rejected\n' "$1"
}

short() { git_in rev-parse --short "$1"; }

# bump NAME VERSION EXPECTED SUBJECT [BODY]
bump() {
  start "$1" "$2"
  commit "${@:4}"
  expect_version "$1" "$3"
}

bump feat 0.4.6 0.5.0 "feat: add a maintenance capability"
bump feat-scoped 0.4.6 0.5.0 "feat(skills): add a skill"
bump fix 0.4.6 0.4.7 "fix: correct an audit result"
bump perf 0.4.6 0.4.7 "perf: cache the advisory database"
bump refactor 0.4.6 0.4.7 "refactor: split the analyzer"
bump revert 0.4.6 0.4.7 "revert: restore the old parser"
bump build 0.4.6 0.4.7 "build: change the release profile"
bump chore 0.4.6 0.4.7 "chore: tidy the manifest"
bump security-deps 0.4.6 0.4.7 "chore(deps): bump rustls" "Fixes RUSTSEC-2099-0001."
bump docs 0.4.6 0.4.6 "docs: explain the exit codes"
bump style 0.4.6 0.4.6 "style: reformat"
bump test 0.4.6 0.4.6 "test: cover the parser"
bump ci 0.4.6 0.4.6 "ci: tune the build matrix"
bump routine-deps 0.4.6 0.4.6 "chore(deps): bump serde"
bump release-commit 0.4.6 0.4.6 "chore(release): bump version to v0.4.6"
bump unconventional 0.4.6 0.4.6 "Merge pull request #1 from example/branch"
bump docs-body-feat 0.4.6 0.4.6 "docs: describe commit types" "feat: is the type for features"
bump minor-rollover 0.9.9 0.10.0 "feat: add a capability"
bump patch-rollover 0.4.9 0.4.10 "fix: correct a result"

start feat-then-fix 0.4.6
commit "feat: add a capability"
commit "fix: correct it"
expect_version feat-then-fix 0.5.0

start fix-then-feat 0.4.6
commit "fix: correct a result"
commit "feat: add a capability"
expect_version fix-then-feat 0.5.0

start two-feats 0.4.6
commit "feat: add one capability"
commit "feat: add another"
expect_version two-feats 0.5.0

start nothing-new 0.4.6
expect_version nothing-new 0.4.6

start breaking-subject 0.4.6
commit "feat!: replace a public interface"
expect_failure breaking-subject "major releases are disabled; breaking marker in $(short HEAD)"

start breaking-scoped 0.4.6
commit "fix(api)!: change a result"
expect_failure breaking-scoped "major releases are disabled; breaking marker in $(short HEAD)"

start breaking-footer 0.4.6
commit "feat: replace a public interface" "BREAKING CHANGE: callers must use the new interface"
expect_failure breaking-footer "major releases are disabled; breaking marker in $(short HEAD)"

start breaking-hyphen 0.4.6
commit "fix: change a result" "BREAKING-CHANGE: the result has a new shape"
expect_failure breaking-hyphen "major releases are disabled; breaking marker in $(short HEAD)"

start breaking-capitalised 0.4.6
commit "Feat!: replace a public interface"
expect_failure breaking-capitalised "major releases are disabled; breaking marker in $(short HEAD)"

start breaking-odd-type 0.4.6
commit "feat2!: replace a public interface"
expect_failure breaking-odd-type "major releases are disabled; breaking marker in $(short HEAD)"

start breaking-hash-footer 0.4.6
commit "fix: correct a result" "BREAKING CHANGE #12"
expect_failure breaking-hash-footer "major releases are disabled; breaking marker in $(short HEAD)"

start breaking-skipped-type 0.4.6
commit "docs!: rewrite the contract"
expect_failure breaking-skipped-type "major releases are disabled; breaking marker in $(short HEAD)"

start breaking-older 0.4.6
commit "feat!: replace a public interface"
marked=$(short HEAD)
commit "fix: correct a result"
expect_failure breaking-older "major releases are disabled; breaking marker in $marked"

start breaking-side-branch 0.4.6
git_in switch --quiet -c side
commit "fix!: change a result"
marked=$(short HEAD)
git_in switch --quiet main
commit "docs: unrelated"
git_in merge --quiet --no-ff -m "Merge branch 'side'" side
expect_failure breaking-side-branch "major releases are disabled; breaking marker in $marked"

start breaking-mention 0.4.6
commit "fix: correct a result" "This is not a BREAKING CHANGE: it only says the words mid-line."
expect_version breaking-mention 0.4.7

start breaking-before-tag 0.4.5
commit "feat!: replace a public interface"
printf '[package]\nname = "fixture"\nversion = "0.4.6"\n' > "$repo/Cargo.toml"
git_in commit --quiet -am "chore(release): bump version to v0.4.6"
git_in tag v0.4.6
commit "fix: correct a result"
expect_version breaking-before-tag 0.4.7

start major-tag 0.4.6
git_in tag v1.0.0
commit "fix: correct a result"
expect_failure major-tag "major releases are disabled; found tag v1.0.0"

start major-tag-high 0.4.6
git_in tag v9.0.0
expect_failure major-tag-high "major releases are disabled; found tag v9.0.0"

start major-manifest 1.2.3
commit "fix: correct a result"
expect_failure major-manifest "Cargo.toml version is not 0.MINOR.PATCH: 1.2.3"

start missing-tag 0.4.6
git_in tag --delete v0.4.6 >/dev/null
commit "fix: correct a result"
expect_failure missing-tag "tag v0.4.6 does not exist; fetch tags before computing a version"

start tag-elsewhere 0.4.6
git_in switch --quiet --orphan other
git_in commit --quiet --allow-empty -m "chore: unrelated history"
git_in tag --force v0.4.6 >/dev/null
git_in switch --quiet main
commit "fix: correct a result"
expect_failure tag-elsewhere "tag v0.4.6 is not an ancestor of HEAD"

start collision 0.4.6
git_in switch --quiet --orphan other
git_in commit --quiet --allow-empty -m "chore: unrelated history"
git_in tag v0.4.7
git_in switch --quiet main
commit "fix: correct a result"
expect_failure collision "computed tag already exists: v0.4.7"

start minor-limit 0.999999999.0
commit "feat: add a capability"
expect_failure minor-limit "computed version is out of range: 0.1000000000.0"

start tag-ahead-of-manifest 0.4.6
commit "chore: tidy the manifest"
git_in tag v0.4.7
commit "fix: correct a result"
expect_failure tag-ahead-of-manifest "git cliff proposed an unexpected version: 0.4.8 (current 0.4.6)"

# A copy of the script beside an unreadable config, so git-cliff itself fails.
start cliff-error 0.4.6
commit "fix: correct a result"
mkdir -p "$POLICY_TMP/broken/scripts"
cp "$SCRIPT_DIR/next-version.sh" "$POLICY_TMP/broken/scripts/next-version.sh"
printf '[git\n' > "$POLICY_TMP/broken/cliff.toml"
SCRIPT_DIR="$POLICY_TMP/broken/scripts" expect_failure cliff-error "git cliff could not compute a version"
if [[ $(wc -l < "$repo.err") -lt 2 ]]; then
  printf 'FAIL cliff-error: the error from git-cliff was not printed\n' >&2
  exit 1
fi
printf 'PASS cliff-error -> the error from git-cliff is printed\n'

start no-manifest 0.4.6
git_in rm --quiet Cargo.toml
git_in commit --quiet -m "chore: remove the manifest"
expect_failure no-manifest "Cargo.toml not found at the repository root"

cliff_calls=$(grep -c 'trace: exec: git-cliff ' "$GIT_TRACE_LOG" || true)
offline_calls=$(grep -c 'trace: exec: git-cliff .*--offline' "$GIT_TRACE_LOG" || true)
if [[ "$cliff_calls" -eq 0 || "$cliff_calls" != "$offline_calls" ]]; then
  printf '%s\n' "FAIL offline: $offline_calls of $cliff_calls git-cliff calls passed --offline" >&2
  exit 1
fi
printf 'PASS offline -> every git-cliff call passed --offline\n'

printf 'release policy tests passed\n'
