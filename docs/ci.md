# CI and publishing

## Local validation

Install Python 3.14.7 and uv 0.12.8, then run from this repository:

```sh
bash scripts/ci.sh
```

To retain the validated wheel and sdist, pass a new output directory.

```sh
bash scripts/ci.sh /tmp/new-llms-txt-distributions
```

The output directory must not exist. Relative output paths are relative to this
repository. `CI_KEEP_TEMP=1 bash scripts/ci.sh` retains the temporary workspace
and prints its path for inspection; otherwise it is removed on exit.

Every run starts with a fresh workspace, uv cache, development environment,
dependency wheel directory, and runtime environment. It copies the current
provider sources into a temporary checkout and resolves the published SDK from
the candidate requirements.
The checks are:

1. Build the wheel from the new sdist with Python 3.14.7 and `uv build --no-sources`. Install the editable provider and development group with the selected SDK in a fresh environment.
2. `ruff check src tests scripts`, `ruff format --check src tests scripts`,
   `bash -n scripts/ci.sh`, and the existing `pytest -q` provider suite.
3. `twine==7.0.0 check --strict` on both artifacts. Twine 7 supports the
   Metadata-Version 2.5 emitted by the current build backend; 6.2.0 rejects it.
4. Install the candidate with the selected SDK wheel and its runtime dependencies in a separate environment and run `uv pip check`.
5. `python -I scripts/check_wheel.py` outside the source tree verifies the
   installed version, plugin entry point, imports from the runtime environment,
   and exact `LICENSE`/`NOTICE` contents in both distributions. A real localhost
   HTTP server checks the empty index, staging, commit, document content and
   MIME types, withdrawal/404 responses, and shutdown using runtime packages
   plus the standard library only.

The script fails at the first unsuccessful check. It does not use `--no-deps`,
skip existing tests, or publish anything. Index access is required even if a
developer already has packages cached. `PYTHON_VERSION` may explicitly override
the local interpreter request; GitHub uses 3.14.7.

To check workflow and shell syntax locally, install
[actionlint](https://github.com/rhysd/actionlint) 1.7.12 and run:

```sh
actionlint .github/workflows/*.yml
bash -n scripts/ci.sh
git diff --check
```

## GitHub workflows

`ci.yml` runs on pushes to `main`, pull requests, manual dispatch, and calls from
the publish workflow. It uses `ubuntu-24.04`, Python 3.14.7, uv 0.12.8, read-only
repository permissions, SHA-pinned actions, a 20-minute timeout, and the same
local script. Only successfully validated provider distributions are uploaded
as the `python-distributions` artifact, retained for seven days. The SDK wheel
is a validation dependency and is not part of that upload.

Package CI runs the Ruff hooks on tracked files, including Python scripts
with a shebang and no filename extension. Dispatch `quality.yml` to run the
same hooks separately.

Package validation keeps Ruff, pytest and pytest-asyncio at their development
lockfile versions. It selects the latest stable published Toolframe versions that
satisfy the candidate wheel and test requirements. The `toolframe-pypi-selection`
artifact contains the selected dependency wheels, their versions and SHA-256
digests in `latest/selection.json`, and the candidate wheel and sdist hashes
in `candidate.sha256`. Set `TOOLFRAME_CI_SELECTION` to a new absolute directory
to retain the dependency selection during a local run.

The latest SDK job verifies and reuses those wheels. The minimum SDK job uses
the declared inclusive SDK floor. It selects compatible test dependencies up to
the versions selected for this run. Both jobs load the candidate in an SDK worker and run package
tests. The weekly workflow tests latest, and a manual compatibility run tests
both endpoints against one candidate. Publishing waits for both and checks the
release files against `candidate.sha256` before upload.

`publish.yml` publishes to PyPI only on manual dispatch. It first requires
`GITHUB_REF` to equal `refs/tags/v<project.version>` exactly; branch runs and
mismatched tags fail.
It calls CI from the same workflow revision and checks out `github.sha`, then
downloads the artifacts from that run without rebuilding them. Only the final
job has `id-token: write`, uses the `pypi` GitHub environment, and invokes
the PyPA publishing action with the PyPI upload URL. Publication runs
for the same tag queue without cancelling one another.

## Publication

See [releasing](releasing.md) for dependency order, Trusted Publisher bindings, version tags and consumer installation checks.
