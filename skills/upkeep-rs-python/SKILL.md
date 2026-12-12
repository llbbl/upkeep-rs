---
name: upkeep-rs-python
version: 0.4.10
description: Report and upgrade outdated or vulnerable Python dependencies in uv and Poetry projects
allowed-tools: Bash, Read, Grep, Glob, Edit
---

# /upkeep-rs-python - Python Dependency Maintenance

**IMPORTANT:** Always use `cargo upkeep python` to report on a Python project.
It normalizes `uv` and Poetry into one JSON shape and says what it could not measure.

## Do NOT Use
- `uv tree --outdated` or `uv audit` - use `cargo upkeep python --json` instead
- `poetry show --outdated` - use `cargo upkeep python --json` instead
- `pip list --outdated` - it describes an environment, not the project
- `pip install` or bare `python` - change dependencies only through the project's own manager

Trigger: User asks about outdated or vulnerable Python dependencies, or wants to upgrade them.

Goal: Report what was measured and what was not, then upgrade one dependency at a time with verification.

## Workflow
1. Run `cargo upkeep python --json` from inside the Python project. The report is on stdout even when the exit status is nonzero, except when no supported manager can be detected (no project files, or `uv` or `poetry` is not installed): then there is only an error on stderr.
2. Read `manager.name` (`uv`, `poetry`, `pip` or `pip_tools`). It is detected from the project's files, not chosen by a flag.
3. Read `complete` and `unavailable[]` before any finding. Each entry has `name` (`outdated` or `security`), `reason` (`not_installed`, `failed` or `unsupported`) and `detail`. Report every entry first.
4. A report that is `null` was not measured. Never describe a `null` `outdated` or `security` as clean; only an empty `packages` or `findings` list is a measured zero.
5. If the manager is `pip` or `pip_tools`, both capabilities are `unsupported` and the run exits 1. Say so, quote the `detail`, and stop.
6. Report `outdated.packages` by `update_type` (`epoch`, `major`, `minor`, `patch`, `qualifier`, `unclassified`) and `scope` (`direct`, `transitive`, `unknown`).
7. Report `security.findings` with `id`, `package`, `installed_version` and `fixed_versions`. A `null` `fixed_versions` means the source reported none; `[]` means the advisory names no fix.
8. Relay `warnings[]`.

## Manager Limits
- uv publishes no severity, so every finding has `severity: unknown`. Do not rank findings by severity or call an `unknown` finding low.
- Poetry has no scanner. Under Poetry `security` is always `unsupported`, `complete` is always `false`, and a dedicated scanner is needed for vulnerabilities.
- The command is read-only and needs a lockfile. Without `uv.lock` or `poetry.lock` it fails with the manager's own message; ask before creating one.

## Upgrades
For each dependency, one at a time:
- Create a branch named `deps/<package>`.
- uv: `uv lock --upgrade-package <package>`, then `uv sync`.
- Poetry: `poetry update <package>`.
- If the declared constraint excludes the target version, raise the constraint instead: `uv add "<package>>=<version>"` or `poetry add "<package>@^<version>"`.
- If the package is declared in a dependency group, pass that group to `uv add` or `poetry add` with `--group <group>`.
- Run the project's tests.
- Re-run `cargo upkeep python --json` and confirm the entry or finding is gone.
- If success, commit and open a PR with `gh`. If failure, roll back and report the failure details.

## Safety Rules
- One dependency per commit and per PR.
- Fix a vulnerable transitive package by upgrading it in the lockfile, not by adding it as a direct dependency.
- Treat `epoch` and `major` as high risk, `minor` as medium, `patch` as low. Read the release notes for `qualifier` and `unclassified`.
- Do not add Claude attribution in commits or PRs.

## CI Gates
- Coverage: `cargo upkeep python --require-complete=outdated,security`. Name both capabilities; `--require-complete=outdated` alone passes on a Poetry project with nothing scanned.
- Findings: `cargo upkeep python --fail-on-vulnerability <critical|high|moderate|low|any>`. An `unknown` severity satisfies every threshold, so under uv any finding fails it. Under Poetry it can never fail.
- Without a gate, findings exit 0. Exit 1 means the run failed, measured nothing, or a gate rejected the result.

## Reporting
- State the manager and its version, then what was not measured and why.
- Provide a table: package, current, latest, update type, scope, advisories, fixed versions.
- Call out any test failure with next steps.

## Example
User: "Check this Python project's dependencies."
Assistant:
```bash
cargo upkeep python --json
git checkout -b deps/requests
uv lock --upgrade-package requests
uv sync
```
- Report the manager, any `unavailable[]` entries, then outdated packages and findings.
- Run the tests, re-run the report, commit and open a PR.
