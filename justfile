set shell := ["bash", "-eu", "-o", "pipefail", "-c"]

default:
  @just --list

help:
  @just --list

# Build the project
build:
  cargo build

# Build release binary
build-release:
  cargo build --release

# Run the CLI with arguments
run *args:
  cargo run -- {{args}}

# Run tests
test:
  cargo test
  just test-installer

# Run fixture-driven installer tests without network access
test-installer:
  bash ./tests/install.sh

# Refresh the living Python fixtures by hand (uv, poetry or all); needs uv, Poetry,
# jq and the network. Kept out of `just check` because CI installs neither tool.
capture-python-fixtures tool="all":
  bash ./scripts/capture-python-fixtures.sh {{tool}}

# Exercise the release rules with the policy-pinned git-cliff 2.14.2.
# Kept out of `just check` so ordinary Rust development needs no external tool.
test-release-policy:
  bash ./scripts/test-release-policy.sh

# Verify pull request titles against the commit subject rules.
test-subject-policy:
  bash ./scripts/check-subject_test.sh

# Run tests with output
test-verbose:
  cargo test -- --nocapture

# Run tests and watch for changes
test-watch:
  cargo watch -x test

# Fast-forward local main from origin before cutting a branch or opening a PR
sync:
  bash ./scripts/sync.sh

# Run clippy linter
lint:
  cargo clippy --locked --all-targets -- -D warnings

# Run clippy and fix issues
lint-fix:
  cargo clippy --all-targets --fix --allow-dirty --allow-staged

# Format code
format:
  cargo fmt

# Check formatting without changing files
format-check:
  cargo fmt --check

# Run all checks (lint, format, test)
check:
  just format-check
  just lint
  just test

# Full CI pipeline
ci:
  just check
  just build-release

# Clean build artifacts
clean:
  cargo clean

# Generate changelog
changelog:
  git cliff -o CHANGELOG.md

# Preview unreleased changes
changelog-preview:
  git cliff --unreleased

# Bump patch version (0.0.x)
bump-patch:
  just bump-version patch

# Bump minor version (0.x.0)
bump-minor:
  just bump-version minor

# Write an explicit version to every place it appears
set-version version:
  #!/usr/bin/env bash
  set -euo pipefail
  CURRENT=$(grep '^version = ' Cargo.toml | head -1 | sed 's/version = "\(.*\)"/\1/')
  NEW="{{version}}"
  # `sed -i.bak` is the portable spelling. Bare `-i ''` is macOS-only and bare `-i`
  # is GNU-only; this recipe runs both locally and on ubuntu in CI.
  sed -i.bak "s/^version = \"$CURRENT\"/version = \"$NEW\"/" Cargo.toml && rm -f Cargo.toml.bak
  # Update only this crate's own lockfile entry. `cargo generate-lockfile` re-resolves
  # the whole graph, which can pull newer transitive deps into a release commit — and
  # resolver v2 is not MSRV-aware, so that can silently break the declared rust-version.
  cargo update --workspace
  # Update skill versions
  for skill in skills/upkeep-rs-*/SKILL.md; do
    sed -i.bak "s/^version: .*/version: $NEW/" "$skill" && rm -f "$skill.bak"
  done
  echo "Set version: $CURRENT -> $NEW"

# Print the next version from conventional commits: a minor for a feature, a
# patch for other releasing types. Fails on a breaking marker.
next-version:
  bash ./scripts/next-version.sh

# Bump from conventional commits using the same policy as `next-version`
bump-auto:
  #!/usr/bin/env bash
  set -euo pipefail
  CURRENT=$(grep '^version = ' Cargo.toml | head -1 | sed 's/version = "\(.*\)"/\1/')
  NEXT=$(just next-version)
  if [ "$NEXT" = "$CURRENT" ]; then
    echo "No releasable commits since v$CURRENT; nothing to bump."
    exit 0
  fi
  just set-version "$NEXT"

# Bump version by type (patch or minor)
bump-version bump:
  #!/usr/bin/env bash
  set -euo pipefail
  CURRENT=$(grep '^version = ' Cargo.toml | head -1 | sed 's/version = "\(.*\)"/\1/')
  IFS='.' read -r major minor patch <<< "$CURRENT"
  case "{{bump}}" in
    patch) patch=$((patch + 1)) ;;
    minor) minor=$((minor + 1)); patch=0 ;;
    major) echo "Major releases are disabled."; exit 1 ;;
    *) echo "Invalid bump type: {{bump}}"; exit 1 ;;
  esac
  just set-version "$major.$minor.$patch"

# Commit version bump and create tag
commit-version:
  #!/usr/bin/env bash
  set -euo pipefail
  VERSION=$(grep '^version = ' Cargo.toml | head -1 | sed 's/version = "\(.*\)"/\1/')
  git add Cargo.toml Cargo.lock skills/upkeep-rs-*/SKILL.md
  git commit -m "chore(release): bump version to v$VERSION"
  git tag "v$VERSION"
  echo "Created tag v$VERSION"
  echo "Push with: git push origin main --tags"

# Show current version
show-version:
  @grep '^version = ' Cargo.toml | head -1 | sed 's/version = "\(.*\)"/\1/'

# Install the CLI locally
install:
  cargo install --path .

# Uninstall the CLI
uninstall:
  cargo uninstall cargo-upkeep

# Run security audit
audit:
  cargo upkeep audit

# Check outdated dependencies
deps:
  cargo upkeep deps

# Run quality check
quality:
  cargo upkeep quality
