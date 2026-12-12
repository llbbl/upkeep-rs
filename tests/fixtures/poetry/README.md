# Poetry output fixtures

Real output from `Poetry 2.4.2`, captured against throwaway Python projects
created for the purpose. Nothing here comes from any user's project.
`../README.md` explains the frozen and living sets and how to refresh the living
one.

## Inventory

| File | Set | What it pins |
| --- | --- | --- |
| `frozen/show-latest.json` | frozen | The full listing's shape; see below. Lock not retained, never regenerate; `living/groups` is its successor. |
| `frozen/show-latest-top-level.json` | frozen | The direct-dependency listing the scope diff reads; see below. Lock not retained, never regenerate. |
| `frozen/show-renamed-latest.json` | frozen | Hand-written drift: two entries whose `latest_version` is renamed to `latest`. `outdated` must be reported as `failed`. |
| `frozen/show-latest-sources.json` | frozen | `poetry show --latest --format json` (with `POETRY_VIRTUALENVS_CREATE=false`) from a throwaway project shaped like `living/sources`, plus a git dependency on a one-commit local repository made for the capture; pretty-printed with `jq '.'`, otherwise verbatim, and no absolute path appeared in it. Lock not retained, never regenerate. Poetry suffixes the path entry's version with `../localpkg` and the git entry's with the commit (`1.0.0 ad1df65`); the adapter leaves both out, so only `six` is checked. |
| `frozen/show-latest-text.txt` | frozen | `poetry show --latest --format text` (with `POETRY_VIRTUALENVS_CREATE=false`) on `living/groups`: exit 0 and a text listing on stdout, which the adapter must report as `failed` rather than parse. Byte-for-byte, with no path in it. |
| `frozen/stderr/show-no-lockfile.txt` | frozen | Stderr of `poetry show --latest --format json` with `POETRY_VIRTUALENVS_CREATE=false` in a project with no `poetry.lock` (exit 1). Served by the CLI test for a failed listing; its first line alone is that test's silent failure. |
| `frozen/probe/show-format-current.stderr` | frozen | Poetry 2.4.2 rejecting the probe value for `--format`, listing `json`. |
| `frozen/probe/show-unknown-option.stderr` | frozen | Poetry 2.4.2 for a flag it does not have, which is how a Poetry predating `poetry show --format` answers. |
| `living/VERSIONS` | living | Poetry version, platform and UTC date of the last refresh. |
| `living/groups/pyproject.toml.fixture` | living | Stale pins: `requests[socks]==2.19.1`, `jinja2==2.11.2`, unpinned `six`, `packaging==21.0` in an extra, `click==7.0` in `dev`, and an optional `docs` group (`markupsafe==1.1.1`, `pyyaml==5.3`) that `poetry show` does not read, so `pyyaml` is absent. |
| `living/groups/poetry.lock.fixture` | living | Lock for `groups`. |
| `living/groups/show-latest.json` | living | Full listing for `groups`. |
| `living/groups/show-latest-top-level.json` | living | Direct-dependency listing for `groups`. |
| `living/sources/pyproject.toml.fixture` | living | `six` from the index and `localpkg` as a `develop` path dependency. |
| `living/sources/poetry.lock.fixture` | living | Lock for `sources`. |
| `living/sources/show-latest.json` | living | Full listing for `sources`; Poetry reports `localpkg`'s version as `1.1.0 ../localpkg`, and the adapter leaves that entry out of `checked` and `packages`. |
| `living/sources/show-latest-top-level.json` | living | Direct-dependency listing for `sources`. |
| `living/localpkg/pyproject.toml.fixture` | living | The path dependency of `sources`; not a project of its own. |
| `living/current/pyproject.toml.fixture` | living | Unpinned `six` and `idna`, re-locked on every refresh. |
| `living/current/poetry.lock.fixture` | living | Lock for `current`. |
| `living/current/show-latest.json` | living | Full listing for `current`: nothing outdated. |
| `living/current/show-latest-top-level.json` | living | Direct-dependency listing for `current`. |

## The project behind the frozen listings

It pinned deliberately stale versions so that the listing had something to
report, and left `six` unpinned so that one direct dependency would be
*current*. Its lockfile was not kept, so these captures can never be
regenerated:

```toml
[project]
name = "demo-app"
version = "0.1.0"
requires-python = ">=3.10,<4.0"
dependencies = [
    "requests[socks] (==2.19.1)",
    "pyyaml (==5.3)",
    "flask (==2.0.0)",
    "six",
]

[project.optional-dependencies]
extra-feature = ["packaging (==21.0)"]

[dependency-groups]
dev = ["click (==8.0.1)"]

[tool.poetry.group.docs.dependencies]
markupsafe = "2.0.0"

[build-system]
requires = ["poetry-core>=2.0.0,<3.0.0"]
build-backend = "poetry.core.masonry.api"
```

`jinja2`, `werkzeug`, `itsdangerous`, `urllib3`, `idna`, `chardet`, `certifi`,
`pyparsing`, and `pysocks` are all transitive, which is what makes the scope diff
below testable.

## `frozen/show-latest.json`

`poetry show --latest --format json`, run with `POETRY_VIRTUALENVS_CREATE=false`
and after `poetry install`. Pretty-printed with `jq '.'` — Poetry emits it as one
long line — and otherwise **verbatim**: no entries removed, no fields edited.

Three things it is here to pin:

- the payload is exactly `{name, installed_status, version, latest_version,
  description}`. There is no `groups`, no `extras`, and no `marker` **anywhere**
  in it, which is why the adapter reports all three as `null` / `not_reported`
  rather than as `[]`. That negative is the single most load-bearing fact in this
  directory.
- `latest_version` is **present on every entry**, including packages that are
  already current — the opposite of `uv tree`, which omits the field to mean
  "up to date". The adapter compares the two versions itself.
- `--latest` lists all sixteen packages, not just the ten that are behind. That
  is why the adapter runs `--latest` rather than `--outdated`: under `--outdated`,
  `checked` would equal `outdated` on every run and the denominator would say
  nothing. Verified against this project that the derived outdated subset is
  exactly the ten names `poetry show --outdated` returns.

## `frozen/show-latest-top-level.json`

`poetry show --latest --top-level --format json`, captured the same way and
pretty-printed the same way. Seven entries, the project's seven direct
dependencies across `[project.dependencies]`, `[project.optional-dependencies]`,
`[dependency-groups]`, and `[tool.poetry.group]`.

This file is the *only* source of direct-versus-transitive: Poetry's JSON carries
no such field, so the adapter diffs the two listings by normalized name.

`six` is the entry that makes the pairing meaningful. It is direct **and** up to
date, so it appears here while appearing in no outdated listing at all. Without
it, a `--top-level` that actually returned "the outdated direct dependencies"
would be indistinguishable from one that returns direct dependencies, and the
scope test would pass against a wrong premise.

## What is deliberately absent

There is no security fixture, and there is no command to capture one from.
Poetry ships no vulnerability scanner — `poetry check` validates
`pyproject.toml` against the lockfile — so the adapter reports `security` as
`unsupported` rather than as a missing tool or a clean scan.
