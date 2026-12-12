# Releasing

Releases are automated. A releasable commit merged to `main` makes the release
workflow calculate a version, run `just check`, update versioned files and the
changelog, tag the commit, and publish it. Publishing to crates.io cannot be
undone, so check the result before merging:

```bash
just next-version
just changelog-preview
```

Do not bump versions or create tags by hand during the normal release flow.

The bump rules are verified against the pinned `git-cliff 2.14.2` used by both
pull-request CI and the release workflow. Run the same isolated fixture locally
when changing `cliff.toml` or release automation:

```bash
just test-release-policy
```

This check downloads no project dependencies, but it requires that exact
`git-cliff` version. It is deliberately separate from `just check`, so the
ordinary Rust development loop and Cargo cache do not depend on a release tool.

## Version policy

Major releases are disabled. Every version is `0.MINOR.PATCH`, and the commits
merged since the last release decide which number moves:

- `feat:` releases the next **minor** (for example, `0.4.7` to `0.5.0`). It takes
  precedence over any patch-level commit in the same range.
- `fix:`, `perf:`, `refactor:`, `revert:`, `build:`, and releasable `chore:`
  commits release the next **patch**.
- `docs:`, `style:`, `test:`, `ci:`, `chore(release):`, and routine
  `chore(deps):` commits do not release. A security-relevant `chore(deps):`
  remains releasable.
- A breaking marker stops the release. `just next-version` fails when any commit
  since the last release has `!` before the colon of its subject, or a footer
  line that starts with `BREAKING CHANGE` or `BREAKING-CHANGE` followed by `:`
  or ` #`. It never chooses a bigger version instead.

Keep prefixes truthful; do not label a feature as a fix to control the version.
Pull requests are squash-merged and the pull request title becomes the commit
subject on `main`, so the title decides the release. `just test-subject-policy`
runs the rules a title is checked against, and the `PR title` check applies them
to every pull request.

Three things enforce the major-version rule independently: `just next-version`
refuses a manifest, a tag, or a computed version outside `0.MINOR.PATCH`; both
release workflows refuse a tag that is not `v0.MINOR.PATCH`; and a repository
ruleset blocks creating any tag that matches `v1` or higher.

Computing the next version reads only local commits and tags. It makes no
network requests, and when it fails it prints git-cliff's own error.

### If a breaking marker reaches `main`

The automatic release stays blocked for as long as the marked commit is newer
than the last release tag. Cut one release by hand to move past it:

```bash
just set-version 0.Y.Z
git cliff --tag v0.Y.Z -o CHANGELOG.md
git add CHANGELOG.md
just commit-version
git push --atomic origin main v0.Y.Z
```

Pushing the tag starts the release workflow. Automation resumes with the next
merge.

## `main` moves after a merge, not at it

The release workflow pushes its `chore(release)` bump commit to `main` from the
`Compute version` job, roughly two and a half minutes after a releasable pull
request merges. A branch cut inside that window starts one commit stale, and
nothing says so until a later rebase or a confusing `Cargo.toml` version.

Run this before cutting a branch:

```bash
just sync
```

It fetches, then waits out an in-flight release's `Compute version` job — and
only that job, because the remaining ten minutes of a release move no refs —
before fast-forwarding local `main` and reporting whether it actually moved.
When no release is in flight it waits for nothing.

It is safe to run from a feature branch with uncommitted changes: it never
checks out, stashes, or rebases. If the current branch is behind `main` it says
so and prints the rebase command rather than running it for you.

Running it before opening a pull request from a long-lived branch is worthwhile
too, since such a branch drifts from `main` for the same reason.
