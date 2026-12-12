#!/usr/bin/env bash
set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
config="$script_dir/../cliff.toml"
# Nine digits per field keep the arithmetic far from overflow.
version='^0\.(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})$'

fail() {
  printf 'next-version: %s\n' "$1" >&2
  exit 1
}

top=$(git rev-parse --show-toplevel 2>/dev/null) || fail "not inside a git repository"
[[ -f "$top/Cargo.toml" ]] || fail "Cargo.toml not found at the repository root"
current=$(sed -n 's/^version = "\(.*\)"$/\1/p' "$top/Cargo.toml" | sed -n '1p')
[[ "$current" =~ $version ]] || fail "Cargo.toml version is not 0.MINOR.PATCH: ${current:-none}"
minor=${BASH_REMATCH[1]} patch=${BASH_REMATCH[2]}

major_tag=$(git tag --merged HEAD --list 'v[1-9]*' | sed -n '1p')
[[ -z "$major_tag" ]] || fail "major releases are disabled; found tag $major_tag"
git rev-parse --quiet --verify "refs/tags/v$current^{commit}" >/dev/null ||
  fail "tag v$current does not exist; fetch tags before computing a version"
git merge-base --is-ancestor "v$current" HEAD ||
  fail "tag v$current is not an ancestor of HEAD"

# Wider than the conventional grammar on purpose: git-cliff also reads a type with
# digits or punctuation, and a footer written as `BREAKING CHANGE #n`, as breaking.
breaking_subject='^[^[:space:]():!]+(\([^)]*\))?!:'
breaking_line=$'(^|\n)BREAKING[ -]CHANGE(:| #)'
for hash in $(git rev-list "v$current..HEAD"); do
  message=$(git show --no-patch --format=%B "$hash")
  subject=${message%%$'\n'*}
  if [[ "$subject" =~ $breaking_subject || "$message" =~ $breaking_line ]]; then
    fail "major releases are disabled; breaking marker in $(git rev-parse --short "$hash")"
  fi
done

# Offline because the bump depends only on local commits and tags; the changelog
# template would otherwise make git-cliff query the GitHub API unauthenticated.
errors=$(mktemp)
trap 'rm -f "$errors"' EXIT
if ! bumped=$(git cliff --config "$config" --offline --bumped-version 2>"$errors"); then
  cat "$errors" >&2
  fail "git cliff could not compute a version"
fi
next=$(printf '%s\n' "$bumped" | sed -n '$p')
next=${next#v}

# git-cliff only chooses between these three; anything else means its rules changed.
case "$next" in
  "$current" | "0.$minor.$((patch + 1))" | "0.$((minor + 1)).0") ;;
  *)
    cat "$errors" >&2
    fail "git cliff proposed an unexpected version: ${next:-none} (current $current)"
    ;;
esac
[[ "$next" =~ $version ]] || fail "computed version is out of range: $next"
if [[ "$next" != "$current" ]] && git show-ref --verify --quiet "refs/tags/v$next"; then
  fail "computed tag already exists: v$next"
fi
printf '%s\n' "$next"
