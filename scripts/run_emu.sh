#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BIGPEMU="${ROOT_DIR}/tools/bigpemu/bigpemu"
ROM="${1:-${ROOT_DIR}/build/cyberviper.cof}"

if [[ ! -x "${BIGPEMU}" ]]; then
    echo "BigPEmu not found at ${BIGPEMU}. Run 'make emu' first." >&2
    exit 1
fi

if [[ ! -f "${ROM}" ]]; then
    echo "ROM not found at ${ROM}. Run 'make' first." >&2
    exit 1
fi

echo "Launching CYBERVIPER 2000 in BigPEmu..."
echo "Controls: Jaguar Keypad 2=UP, 4=LEFT, 6=RIGHT, 8=DOWN (D-pad also works)"
echo "          0/A=START, 5/Pause=PAUSE, */Option=WALL/WRAP, #/C=FX ZONE, 1=MUTE"
exec "${BIGPEMU}" "${ROM}"
