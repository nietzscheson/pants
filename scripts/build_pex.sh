#!/usr/bin/env bash
# Build PEX binaries from uv-managed venvs using Pex's --venv-repository.
#
# This bypasses Pants' slow lockfile generation (pip-based) by leveraging:
#   1. uv sync  — resolves deps in seconds using uv.lock
#   2. pex --venv-repository — packages a PEX from the pre-built venv
#
# Usage:
#   ./scripts/build_pex.sh                  # build all apps
#   ./scripts/build_pex.sh app_1            # build a specific app
#   ./scripts/build_pex.sh app_1 app_2      # build multiple apps

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="${REPO_ROOT}/dist"
VENV_DIR="${REPO_ROOT}/.venv"
APPS_DIR="${REPO_ROOT}/apps"

# Ensure dist directory exists
mkdir -p "${DIST_DIR}"

# Step 1: Sync dependencies with uv (uses uv.lock, very fast)
echo "==> Syncing dependencies with uv..."
uv sync --frozen --quiet
echo "    Done (venv at ${VENV_DIR})"

# Discover which apps to build
if [ $# -gt 0 ]; then
    APPS=("$@")
else
    APPS=()
    for app_dir in "${APPS_DIR}"/*/; do
        app_name="$(basename "${app_dir}")"
        if [ -f "${app_dir}/src/main.py" ]; then
            APPS+=("${app_name}")
        fi
    done
fi

if [ ${#APPS[@]} -eq 0 ]; then
    echo "No apps found to build."
    exit 1
fi

# Step 2: Build PEX for each app
for app_name in "${APPS[@]}"; do
    app_src="${APPS_DIR}/${app_name}/src"

    if [ ! -d "${app_src}" ]; then
        echo "ERROR: ${app_src} does not exist, skipping ${app_name}"
        continue
    fi

    pex_output="${DIST_DIR}/${app_name}.pex"

    echo "==> Building PEX for ${app_name}..."
    echo "    entry_point: uvicorn"
    echo "    sources:     ${app_src}"
    echo "    output:      ${pex_output}"

    pex \
        --venv-repository "${VENV_DIR}" \
        --sources-directory "${app_src}" \
        --entry-point "uvicorn" \
        --python-shebang '/usr/bin/env python3' \
        --output "${pex_output}"

    echo "    Built: ${pex_output} ($(du -h "${pex_output}" | cut -f1))"
done

echo ""
echo "==> All PEX binaries built in ${DIST_DIR}/"
ls -lh "${DIST_DIR}"/*.pex 2>/dev/null
