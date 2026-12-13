#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
EMU_DIR="${ROOT_DIR}/tools/bigpemu"
TARBALL="${ROOT_DIR}/tools/BigPEmu_Linux64_v1221.tar.gz"
URL="https://www.richwhitehouse.com/jaguar/builds/BigPEmu_Linux64_v1221.tar.gz"

mkdir -p "${EMU_DIR}"

if [[ ! -x "${EMU_DIR}/bigpemu" ]]; then
    echo "==> Downloading native Linux x64 BigPEmu (v1.221)..."
    if command -v curl >/dev/null 2>&1; then
        curl -fL --retry 3 -o "${TARBALL}" "${URL}"
    elif command -v wget >/dev/null 2>&1; then
        wget -O "${TARBALL}" "${URL}"
    else
        echo "ERROR: Need curl or wget to download BigPEmu." >&2
        exit 1
    fi
    echo "==> Extracting BigPEmu to ${EMU_DIR}..."
    tar -xzf "${TARBALL}" --strip-components=1 -C "${EMU_DIR}"
    rm -f "${TARBALL}"
    chmod +x "${EMU_DIR}/bigpemu"
else
    echo "==> BigPEmu already installed at ${EMU_DIR}/bigpemu"
fi

echo "==> BigPEmu ready at ${EMU_DIR}/bigpemu"
ls -la "${EMU_DIR}"
