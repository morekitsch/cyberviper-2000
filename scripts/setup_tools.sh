#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TOOLS_SRC="${ROOT_DIR}/tools/src"
TOOLS_BIN="${ROOT_DIR}/tools/bin"

mkdir -p "${TOOLS_SRC}" "${TOOLS_BIN}"

echo "==> Checking build prerequisites..."
for cmd in gcc make git; do
    if ! command -v "${cmd}" >/dev/null 2>&1; then
        echo "ERROR: Missing required tool '${cmd}'." >&2
        exit 1
    fi
done

# 1. Clone and build rmac
if [[ ! -x "${TOOLS_BIN}/rmac" ]]; then
    echo "==> Setting up rmac..."
    if [[ ! -d "${TOOLS_SRC}/rmac" ]]; then
        git clone --depth 1 https://codeberg.org/42Bastian/rmac.git "${TOOLS_SRC}/rmac" || \
        git clone --depth 1 https://github.com/mwenge/rmac.git "${TOOLS_SRC}/rmac"
    fi
    make -C "${TOOLS_SRC}/rmac" -j"$(nproc)"
    cp "${TOOLS_SRC}/rmac/rmac" "${TOOLS_BIN}/rmac"
    chmod +x "${TOOLS_BIN}/rmac"
else
    echo "==> rmac already built at ${TOOLS_BIN}/rmac"
fi

# 2. Clone and build rln
if [[ ! -x "${TOOLS_BIN}/rln" ]]; then
    echo "==> Setting up rln..."
    if [[ ! -d "${TOOLS_SRC}/rln" ]]; then
        git clone --depth 1 https://codeberg.org/42Bastian/rln.git "${TOOLS_SRC}/rln" || \
        git clone --depth 1 https://github.com/mwenge/rln.git "${TOOLS_SRC}/rln"
    fi
    make -C "${TOOLS_SRC}/rln" -j"$(nproc)"
    cp "${TOOLS_SRC}/rln/rln" "${TOOLS_BIN}/rln"
    chmod +x "${TOOLS_BIN}/rln"
else
    echo "==> rln already built at ${TOOLS_BIN}/rln"
fi

echo "==> Toolchain ready:"
ls -lh "${TOOLS_BIN}/rmac" "${TOOLS_BIN}/rln"
