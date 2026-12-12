# `uv` output fixtures

Real output from `uv 0.12.8` (the rows for the probe files name their versions),
captured against throwaway Python projects created for the purpose. Nothing
here comes from any user's project. `../README.md` explains the frozen and
living sets and how to refresh the living one.

## Inventory

| File | Set | What it pins |
| --- | --- | --- |
| `frozen/tree-outdated.json` | frozen | The graph shape the adapter walks; see below. Lock not retained, never regenerate; `living/groups` is its successor. Predates `--all-groups`, so it has no `docs` group root. |
| `frozen/tree-groups-default.json` | frozen | `uv tree --outdated --frozen --format json` on `living/groups`, captured in the same minute as the next row: 3 roots, 11 checked, 8 outdated, no `pyyaml`. |
| `frozen/tree-groups-all.json` | frozen | The same project and lock with `--all-groups` added before `--format`: a fourth root for the `docs` group, and `pyyaml` with it, so 12 checked and 9 outdated. |
| `frozen/audit.json` | frozen | No finding carries a severity; see below. Lock not retained, never regenerate. |
| `frozen/tree-offline.json` | frozen | `UV_CACHE_DIR=<empty> UV_OFFLINE=1 uv tree --outdated --frozen --format json` on the `groups` project: exit 0 and no `latest_version` anywhere, so 11 checked and 0 outdated. |
| `frozen/tree-text-output.txt` | frozen | `uv tree --outdated --frozen --all-groups --no-offline --format text` on `living/groups`: exit 0 and a text tree on stdout, which the adapter must report as `failed` rather than parse. Byte-for-byte, with no path in it. |
| `frozen/audit-text-output.txt` | frozen | Stdout of `uv audit --frozen --output-format text` on `living/groups`: exit 1 (vulnerabilities found) and a text report, which the adapter must report as `failed` rather than parse. Byte-for-byte, with no path in it. |
| `frozen/tree-unknown-package.json` | frozen | A locked package the index does not know gets no `latest_version`: 2 checked, 1 outdated. Captured from `frozen/projects/unknown-package`. |
| `frozen/projects/unknown-package/pyproject.toml.fixture` | frozen | Manifest for the capture above: `six==1.16.0`. |
| `frozen/projects/unknown-package/uv.lock.fixture` | frozen | Lock hand-edited to add `zzz-upkeep-nonexistent-pkg 1.0.0`, which is on no index. |
| `frozen/tree-renamed-resolution.json` | frozen | Hand-written drift: a tree payload with `resolution` renamed to `nodes` and `schema.version` `"2"`. `outdated` must be reported as `failed`. |
| `frozen/tree-renamed-node-kind.json` | frozen | Hand-made drift: `frozen/tree-outdated.json` with `kind` renamed to `type` on every node. `outdated` must be reported as `failed`. |
| `frozen/audit-renamed-vulnerabilities.json` | frozen | Hand-made drift: `frozen/audit.json` with `vulnerabilities` renamed to `findings`, otherwise identical. `security` must be reported as `failed`. |
| `frozen/audit-summary-without-findings.json` | frozen | Hand-made drift: `frozen/audit.json` with an empty `vulnerabilities` list while `summary.vulnerabilities` still counts 6. `security` must be reported as `failed`. |
| `frozen/stderr/tree-no-lockfile.txt` | frozen | Stderr of `uv tree --outdated --frozen --format json` in a project with no `uv.lock` (exit 2). Served by the CLI test for a failed tree beside a measured audit. |
| `frozen/stderr/tree-network-unreachable.txt` | frozen | Stderr of the same command behind a proxy that refuses connections. uv 0.12.8 still prints exactly this with `UV_HTTP_RETRIES=0`, apart from which package's URL is named; with its default retries it adds `error: Request failed after 3 retries in <n>s` first and moves the fetch error to a `Caused by:` line. Served by the CLI test for a run with no network. |
| `frozen/stderr/audit-offline.txt` | frozen | Stderr of `uv audit --frozen --output-format json` with uv offline and nothing cached. Served by the same CLI test, and by the one for a failed audit beside a measured tree. |
| `frozen/probe/tree-current.stderr` | frozen | uv 0.12.8 rejecting the probe value for `uv tree --format`, listing `json`. |
| `frozen/probe/audit-current.stderr` | frozen | uv 0.12.8 rejecting the probe value for `uv audit --output-format`, listing `json`. |
| `frozen/probe/tree-legacy.stderr` | frozen | uv 0.7.11, whose `uv tree` has no `--format`. |
| `frozen/probe/audit-legacy.stderr` | frozen | uv 0.7.11, which has no `audit` subcommand. |
| `living/VERSIONS` | living | uv version, platform and UTC date of the last refresh. |
| `living/groups/pyproject.toml.fixture` | living | Stale pins: `requests[socks]==2.19.1`, `jinja2==2.11.2`, `packaging==21.0` in an extra, `click==7.0` in `dev`, a non-default `docs` group (`markupsafe==1.1.1`, `pyyaml==5.3`) that only `--all-groups` reads, and a win32-only `colorama`. |
| `living/groups/uv.lock.fixture` | living | Lock for `groups`. |
| `living/groups/tree-outdated.json` | living | `uv tree` capture for `groups`, including the `docs` group root and `pyyaml`. |
| `living/groups/audit.json` | living | `uv audit` capture for `groups`. |
| `living/workspace/pyproject.toml.fixture` | living | Workspace root `ws-root`, depending on its two members. |
| `living/workspace/packages/alpha/pyproject.toml.fixture` | living | Member `alpha`: `jinja2==2.11.2`. |
| `living/workspace/packages/beta/pyproject.toml.fixture` | living | Member `beta`: `click==7.0`. |
| `living/workspace/uv.lock.fixture` | living | Lock for `workspace`. |
| `living/workspace/tree-outdated.json` | living | `uv tree` capture for `workspace`; the three members are nodes but not packages. |
| `living/workspace/audit.json` | living | `uv audit` capture for `workspace`. |
| `living/sources/pyproject.toml.fixture` | living | `six` from the index and `localpkg` as an editable path dependency. |
| `living/sources/uv.lock.fixture` | living | Lock for `sources`. |
| `living/sources/tree-outdated.json` | living | `uv tree` capture for `sources`; `localpkg` is a node with no registry source. |
| `living/sources/audit.json` | living | `uv audit` capture for `sources`. |
| `living/localpkg/pyproject.toml.fixture` | living | The path dependency of `sources`; not a project of its own. |
| `living/current/pyproject.toml.fixture` | living | Unpinned `six` and `idna`, re-locked on every refresh. |
| `living/current/uv.lock.fixture` | living | Lock for `current`. |
| `living/current/tree-outdated.json` | living | `uv tree` capture for `current`: nothing outdated. |
| `living/current/audit.json` | living | `uv audit` capture for `current`. |

## `frozen/tree-outdated.json`

The project behind this capture pinned deliberately stale versions so that
both commands had something to report. Its lockfile was not kept, so this
capture can never be regenerated:

```toml
[project]
name = "demo-app"
requires-python = ">=3.10"
dependencies = [
    "requests[socks]==2.19.1",
    "jinja2==2.11.2",
    "pyyaml==5.3",
    "colorama==0.4.1 ; sys_platform == 'win32'",
]

[project.optional-dependencies]
extra-feature = ["packaging==21.0"]

[dependency-groups]
dev = ["click==7.0"]
docs = ["markupsafe==1.1.1"]
```

`uv tree --outdated --frozen --format json`, with two edits:

- every package's `wheels` array was removed — it is several kilobytes of URLs
  and hashes that the adapter never reads
- the absolute project path was rewritten to `/workspace/demo`

Everything the adapter reads is verbatim. Three things it is here to pin:

- `resolution` is a **map** keyed by node id, not a flat `packages` array
- `kind` is either the string `"package"` or one of `{"group": …}` /
  `{"extra": …}` / `"workspace"`, and the group and extra nodes are *aliases* of
  a real package rather than packages of their own
- `latest_version` is **absent** on a package that is already current

Note what is not here. The `docs` group is missing because it is not a default
dependency group and this capture predates `--all-groups`, and `colorama` is
missing because its `sys_platform == 'win32'` marker does not hold on the
machine that captured this.

## `frozen/audit.json`

`uv audit --frozen --output-format json` against the same project, reduced to
six findings across six packages, with `summary.vulnerabilities` recomputed to
match and each `description` truncated to 120 characters. The six were chosen
to cover a null `summary`, a three-entry `aliases` list, and a two-entry
`fix_versions` list.

The shape is verbatim, and the thing it pins hardest is a *negative*: **no
finding carries a severity**, because `uv audit` publishes none. Every finding
therefore normalizes to `unknown`, which satisfies every
`--fail-on-vulnerability` threshold.

## Edits to the other frozen captures

`frozen/tree-offline.json` and `frozen/tree-unknown-package.json` had the same
two edits as `frozen/tree-outdated.json`: `wheels` removed and the project path
rewritten to `/workspace/<project>`. `frozen/tree-groups-default.json` and
`frozen/tree-groups-all.json` went through the capture script's own `jq` filter,
which makes the same two edits. The hand-made drift payloads were
pretty-printed. The stderr and probe files are byte-for-byte what uv wrote.
