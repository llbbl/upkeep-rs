# Test fixtures

`advisory-db/` is a fabricated RustSec database; its own README explains it.
The rest of this file covers the Python fixtures under `uv/` and `poetry/`.

## Two sets: frozen and living

Each tool directory holds two sets, and the directory name is the policy.

**`frozen/`** holds files that are never regenerated:

- historical captures whose source lockfiles were not kept;
- negative cases: an offline run, a package the index does not know, payloads
  with a renamed key, and the stderr of failed runs;
- capability-probe stderr from named tool versions.

Their value is that they do not move. A new frozen case is a new file; an
existing one is not edited or recaptured. A diff to an existing file under
`frozen/` needs a stated reason in review.

**`living/`** holds small real projects: their manifests, their lockfile, and
captures of the exact commands the adapter runs. They are refreshed by hand, as
if they were real projects, when a new uv or Poetry release is worth checking
against, or when the adapter changes what it runs. Tests on living captures
assert only what any honest capture of that project must show: the summary
invariants, the stale pins written into the manifests, and zero outdated
packages for `current`.

`localpkg/` under each `living/` is not a project. It is the path dependency
that `living/sources` points at.

Every file in a tool directory has a row in that directory's README, and a test
fails when one is missing.

## Manifest and lockfile names

Every manifest and lockfile is stored with a `.fixture` suffix
(`pyproject.toml.fixture`, `uv.lock.fixture`, `poetry.lock.fixture`), so that
no dependency scanner or update bot reads the deliberately stale pins as a real
project. A test fails on any real-named manifest or lockfile here. The capture
script strips the suffix only inside a temporary directory.

## Refreshing the living set

There is no scheduled job. CI installs neither uv nor Poetry, and every test
reads the committed captures, so tests need neither tool nor the network.

To refresh, with uv, Poetry, `jq` and network access:

```sh
just capture-python-fixtures          # both tools
just capture-python-fixtures uv       # or: poetry
```

The script, `scripts/capture-python-fixtures.sh`:

1. copies `<tool>/living/` into a temporary directory and strips `.fixture`
   there;
2. locks a project that has no lockfile, brings a lock back in step with an
   edited manifest without upgrading anything else, and re-locks `current` to
   the newest releases every time;
3. runs the adapter's own commands in each project: `uv tree --outdated
   --frozen --all-groups --no-offline --format json` and `uv audit --frozen --output-format json`, or
   `poetry show --latest --format json` and
   `poetry show --latest --top-level --format json` with
   `POETRY_VIRTUALENVS_CREATE=false`;
4. drops uv's `wheels` arrays and advisory `description`s, and rewrites the
   temporary path to `/workspace`;
5. refuses to write anything for a tool when `current` still reports an
   outdated package;
6. writes the captures, the lockfiles and `living/VERSIONS` (tool version,
   platform, UTC date) back into the repository, then deletes the temporary
   directory. It never commits.

Then review the diff, update any README row whose description no longer holds,
run `just check`, and commit the refresh as `test(python): ...`. Two runs on the
same day produce identical files when nothing upstream has changed.

uv filters its resolution for the platform it runs on, so a refresh from a
different platform can legitimately change the captures. `VERSIONS` records
where they came from.

To add a living project, create `<tool>/living/<name>/pyproject.toml.fixture`,
run the recipe (it creates the lock), and add a README row for every new file.
