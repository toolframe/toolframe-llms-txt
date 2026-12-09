#!/usr/bin/env bash
# Run the same isolated checks locally and on GitHub Actions.
set -euo pipefail

repo_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
dist_output=${1:-}

if (( $# > 1 )); then
  printf 'Usage: bash scripts/ci.sh [new-distribution-directory]\n' >&2
  exit 2
fi
if [[ -n "$dist_output" && "$dist_output" != /* ]]; then
  dist_output="$repo_root/$dist_output"
fi
if [[ -n "$dist_output" && -e "$dist_output" ]]; then
  printf 'Distribution output must not already exist: %s\n' "$dist_output" >&2
  exit 2
fi

# Ignore the caller's active development environment.
unset VIRTUAL_ENV PYTHONPATH PYTHONHOME UV_PROJECT_ENVIRONMENT
python=$(uv python find --system --no-project "${PYTHON_VERSION:-3.14.7}")
workspace=$(mktemp -d "${TMPDIR:-/tmp}/toolframe-llms-txt-ci.XXXXXX")
cleanup() {
  if [[ ${CI_KEEP_TEMP:-0} == 1 ]]; then
    printf 'Kept isolated workspace: %s\n' "$workspace"
  else
    rm -rf -- "$workspace"
  fi
}
trap cleanup EXIT
printf 'Isolated workspace: %s\n' "$workspace"
"$python" --version
uv --version
export UV_CACHE_DIR="$workspace/uv-cache"

"$python" - "$repo_root" "$workspace/toolframe-llms-txt" <<'PY'
import shutil
import sys

shutil.copytree(
    sys.argv[1],
    sys.argv[2],
    ignore=shutil.ignore_patterns(
        ".git", ".venv", "dist", "build", ".local", ".issues", "__pycache__", ".pytest_cache", ".ruff_cache",
        "*.egg-info", ".coverage", ".DS_Store",
    ),
)
PY

cd "$workspace/toolframe-llms-txt"
bash -n scripts/ci.sh
uv build --no-sources --python "$python" --out-dir "$workspace/dist"
wheel=("$workspace/dist/"*.whl)
selection=${TOOLFRAME_CI_SELECTION:-"$workspace/selection"}
constraints="$workspace/wheel-constraints.txt"
"$python" scripts/ci_dependencies.py select "${wheel[0]}" "$selection" --install-constraints "$constraints"
uv venv --python "$python" .venv
uv pip install --no-sources --python .venv/bin/python --constraint "$constraints" --group dev --editable .
if [[ ${TOOLFRAME_CI_RUFF_CHECKED:-0} != 1 ]]; then
  .venv/bin/ruff check src tests scripts
  .venv/bin/ruff format --check src tests scripts
fi
.venv/bin/python -m pytest -q

uv tool run --isolated --python "$python" --from twine==7.0.0 \
  twine check --strict "$workspace/dist/"*.whl "$workspace/dist/"*.tar.gz

uv venv --python "$python" "$workspace/wheel-venv"
wheel_python="$workspace/wheel-venv/bin/python"
uv pip install --no-sources --python "$wheel_python" \
  --constraint "$constraints" "${wheel[0]}"
uv pip check --python "$wheel_python"

# Leave the source tree and use isolated imports. Only runtime dependencies are
# installed here; neither editable packages nor the test tools are available.
cd "$workspace"
"$wheel_python" -I "$workspace/toolframe-llms-txt/scripts/check_wheel.py" \
  "$workspace/dist" "$workspace/toolframe-llms-txt"

if [[ -n "$dist_output" ]]; then
  "$python" - "$workspace/dist" "$dist_output" "$repo_root" <<'PY'
from pathlib import Path
import shutil
import sys

destination = Path(sys.argv[2])
if not destination.is_absolute():
    destination = Path(sys.argv[3]) / destination
destination.mkdir(parents=True, exist_ok=False)
for artifact in Path(sys.argv[1]).iterdir():
    if artifact.name.endswith((".whl", ".tar.gz")):
        shutil.copy2(artifact, destination / artifact.name)
print(f"Validated distributions: {destination}")
PY
fi
printf 'All provider, distribution, and installed-wheel checks passed.\n'
