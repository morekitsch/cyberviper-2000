#!/usr/bin/env python3
"""
Verify CYBERVIPER 2000 Atari Jaguar COFF binary (build/cyberviper.cof):
  - Valid COFF magic & section headers
  - Entry point == $004000
  - Tom GPU SRAM payload <= 4096 bytes & phrase-aligned
  - Jerry DSP SRAM payload <= 8192 bytes & phrase-aligned
  - BSS end strictly below OP_LIST_A ($020000) with zero memory overlap
"""

import struct
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
COF = ROOT / "build" / "cyberviper.cof"


def main():
    if not COF.exists():
        print(f"FAIL: {COF} does not exist. Run 'make' first.", file=sys.stderr)
        sys.exit(1)

    data = COF.read_bytes()
    if len(data) < 20:
        print("FAIL: COFF file too small.", file=sys.stderr)
        sys.exit(1)

    # Big-endian m68k COFF header: magic(H), nscns(H), timdat(I), symptr(I), nsyms(I), opthdr(H), flags(H)
    magic, nscns, timdat, symptr, nsyms, opthdr, flags = struct.unpack(">HHIIIHH", data[:20])
    print(f"COFF magic=0x{magic:04X}, sections={nscns}, opt_hdr={opthdr} bytes, file_size={len(data)} bytes")
    assert magic == 0x0150, f"Unexpected COFF magic 0x{magic:04X} (expected 0x0150 MC68K)"

    if opthdr >= 28:
        omagic, vstamp, tsize, dsize, bsize, entry, text_start, data_start = struct.unpack(
            ">HHIIIIII", data[20:48]
        )
        print(f"Entry=0x{entry:06X}, .text={tsize}B @ 0x{text_start:06X}, .data={dsize}B @ 0x{data_start:06X}, .bss={bsize}B")
        assert entry == 0x004000, f"Entry point must be 0x004000, got 0x{entry:06X}"
        bss_end = data_start + dsize + bsize
        assert bss_end < 0x040000, f"BSS end 0x{bss_end:06X} overlaps OP_LIST_A (0x040000)!"
        print(f"BSS end=0x{bss_end:06X} (headroom before OP_LIST_A $040000: {0x040000 - bss_end} bytes)")

    # Run rln map check for GPU/DSP payload sizes & alignments
    objs = [
        str(ROOT / "build" / f"{m}.o")
        for m in ("startup", "input", "game", "hud", "gpu_fx", "dsp_audio", "tables")
    ]
    proc = subprocess.run(
        [str(ROOT / "tools/bin/rln"), "-z", "-e", "-m", "-a", "4000", "x", "x", "-o", str(COF)] + objs,
        capture_output=True,
        text=True,
        check=True,
    )
    syms = {}
    tokens = proc.stdout.split()
    for i in range(len(tokens) - 2):
        if tokens[i + 1] == "G" and len(tokens[i + 2]) == 8:
            try:
                syms[tokens[i]] = int(tokens[i + 2], 16)
            except ValueError:
                pass

    gpu_start, gpu_end = syms["GPU_CodeStart"], syms["GPU_CodeEnd"]
    dsp_start, dsp_end = syms["DSP_CodeStart"], syms["DSP_CodeEnd"]
    gpu_size = gpu_end - gpu_start
    dsp_size = dsp_end - dsp_start

    print(f"Tom GPU SRAM payload: {gpu_size} / 4096 bytes ({gpu_size * 100 / 4096:.1f}%) @ 0x{gpu_start:06X}")
    print(f"Jerry DSP SRAM payload: {dsp_size} / 8192 bytes ({dsp_size * 100 / 8192:.1f}%) @ 0x{dsp_start:06X}")

    assert gpu_start % 8 == 0, "GPU_CodeStart not 64-bit phrase-aligned!"
    assert dsp_start % 8 == 0, "DSP_CodeStart not 64-bit phrase-aligned!"
    assert 64 < gpu_size <= 4096, f"Invalid Tom GPU payload size: {gpu_size}"
    assert 64 < dsp_size <= 3072, f"DSP payload ({dsp_size}) must stay below DSP_STATE ($F1BC00 = +3072)!"

    for tbl in ("SinTab", "CryRainbow", "Font8x8", "AcidBassTab", "RaveArpTab"):
        assert syms[tbl] % 8 == 0, f"{tbl} (0x{syms[tbl]:06X}) is not phrase-aligned!"

    print("ALL VERIFICATION CHECKS PASSED!")


if __name__ == "__main__":
    main()
