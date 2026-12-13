#!/usr/bin/env python3
"""
Generate 1992 Eon / Void Dweller inspired semi-robotic female voice PCM samples
for CYBERVIPER 2000 (Atari Jaguar Jerry DSP 10,387 Hz 8-bit signed PCM).

Pipeline:
  1. Generate crisp British female TTS clips via edge-tts (cached in assets/voices/raw/)
  2. Decode to float32 mono @ 20,774 Hz via ffmpeg
  3. Apply 1992 cyberpunk semi-robotic vocal FX in numpy:
       - Tight silence trim (zero trigger latency)
       - Dual metallic comb resonator (4.8 ms + 6.9 ms feedback -> eerie cyborg timbre)
       - Subtle 195 Hz ring-modulation sheen (12% mix -> robotic edge, 100% intelligible)
       - Short 85 ms warehouse slapback echo (20% mix)
       - Decimate to 10,387 Hz (exact 20,774 / 2) + peak normalize + 8-bit signed PCM
  4. Write assets/voices/*.pcm and src/gen_voices.inc (VoiceTable + .incbin directives)
"""

import subprocess
import sys
from pathlib import Path
import numpy as np

ROOT = Path(__file__).resolve().parent.parent
RAW_DIR = ROOT / "assets" / "voices" / "raw"
PCM_DIR = ROOT / "assets" / "voices"
INC_PATH = ROOT / "src" / "gen_voices.inc"

VOICE = "en-GB-SoniaNeural"
RATE = "-6%"
PITCH = "+2Hz"
SR_WORK = 20774
SR_OUT = 10387

CLIPS = [
    ("vox_jackin",    "Jack in."),
    ("vox_eat",       "Yes."),
    ("vox_combo",     "Hyper combo."),
    ("vox_zone",      "Zone shift."),
    ("vox_overdrive", "Overdrive."),
    ("vox_meltdown",  "System meltdown."),
    ("vox_spacewarp", "Spacewarp!"),
]


def fetch_raw_mp3s():
    RAW_DIR.mkdir(parents=True, exist_ok=True)
    for name, text in CLIPS:
        mp3 = RAW_DIR / f"{name}.mp3"
        if mp3.exists() and mp3.stat().st_size > 500:
            print(f"  [cached] {mp3.name}")
            continue
        print(f"  [tts] Generating {mp3.name}: {text!r}")
        subprocess.run(
            [
                "uvx", "--from", "edge-tts", "edge-tts",
                "--voice", VOICE,
                f"--rate={RATE}",
                f"--pitch={PITCH}",
                "--text", text,
                "--write-media", str(mp3),
            ],
            check=True,
        )


def decode_mp3(mp3_path: Path) -> np.ndarray:
    cmd = [
        "ffmpeg", "-y", "-v", "error",
        "-i", str(mp3_path),
        "-ac", "1", "-ar", str(SR_WORK),
        "-f", "f32le", "pipe:1",
    ]
    out = subprocess.check_output(cmd)
    return np.frombuffer(out, dtype=np.float32).copy()


def semi_robotic_fx(x: np.ndarray, is_short: bool = False) -> np.ndarray:
    # 1. Normalize input and trim leading/trailing silence tightly
    peak = np.max(np.abs(x))
    if peak < 1e-6:
        return np.zeros(1024, dtype=np.float32)
    x = x / peak

    nz = np.where(np.abs(x) > 0.03)[0]
    if len(nz) > 0:
        start = max(0, nz[0] - int(0.008 * SR_WORK))
        end = min(len(x), nz[-1] + int(0.035 * SR_WORK))
        x = x[start:end]

    # Add tail room for metallic resonance & slapback echo
    tail = int((0.12 if is_short else 0.20) * SR_WORK)
    x = np.concatenate([x, np.zeros(tail, dtype=np.float32)])
    n = len(x)

    # 2. Gentle high-pass (remove muddy sub < 140 Hz so it cuts cleanly over rave bass)
    alpha_hp = 0.955
    hp = np.empty_like(x)
    prev_x = 0.0
    prev_y = 0.0
    for i in range(n):
        prev_y = alpha_hp * (prev_y + x[i] - prev_x)
        prev_x = x[i]
        hp[i] = prev_y
    x = hp

    # 3. Dual Metallic Comb Resonators (3.8 ms @ 263 Hz + 5.1 ms @ 196 Hz -> sleek female cyborg sheen!)
    d1 = int(0.0038 * SR_WORK)  # ~79 samples (263 Hz)
    d2 = int(0.0051 * SR_WORK)  # ~106 samples (196 Hz)
    c1 = np.zeros(n, dtype=np.float32)
    c2 = np.zeros(n, dtype=np.float32)
    g1, g2 = 0.48, 0.40
    for i in range(n):
        c1[i] = x[i] + (g1 * c1[i - d1] if i >= d1 else 0.0)
        c2[i] = x[i] + (g2 * c2[i - d2] if i >= d2 else 0.0)
    comb = 0.5 * (c1 + c2)
    comb /= max(np.max(np.abs(comb)), 1e-6)

    # Blend 64% crisp female voice + 36% metallic cyborg comb resonator
    y = 0.64 * x + 0.36 * comb

    # 4. Subtle 240 Hz Ring-Modulation sheen (9% mix -> unmistakable 1992 semi-robotic female edge)
    t = np.arange(n, dtype=np.float32) / SR_WORK
    ring = y * np.sin(2.0 * np.pi * 240.0 * t)
    y = 0.91 * y + 0.09 * ring

    # 5. Short 1992 warehouse metallic slapback echo (82 ms)
    if not is_short:
        de = int(0.082 * SR_WORK)
        echo = np.zeros(n, dtype=np.float32)
        echo[de:] = 0.22 * y[:-de]
        y = y + echo

    # 6. Gentle soft-clipping presence boost (cuts through loud distorted horn pads!)
    y = np.tanh(1.65 * y)

    # 7. Decimate 2:1 to 10,387 Hz with simple 2-tap anti-alias average
    m = (len(y) // 2) * 2
    y10k = 0.5 * (y[0:m:2] + y[1:m:2])

    # Fade last 8ms to zero to avoid any click
    fade = min(80, len(y10k))
    y10k[-fade:] *= np.linspace(1.0, 0.0, fade, dtype=np.float32)

    # Normalize to +/- 124 (8-bit signed PCM)
    y10k /= max(np.max(np.abs(y10k)), 1e-6)
    pcm = np.clip(np.round(y10k * 124.0), -127, 127).astype(np.int8)

    # Pad length to multiple of 8 bytes (phrase aligned for Atari Jaguar!)
    pad = (-len(pcm)) % 8
    if pad:
        pcm = np.concatenate([pcm, np.zeros(pad, dtype=np.int8)])
    return pcm


def process_all():
    PCM_DIR.mkdir(parents=True, exist_ok=True)
    entries = []
    total_bytes = 0

    for name, text in CLIPS:
        mp3 = RAW_DIR / f"{name}.mp3"
        raw = decode_mp3(mp3)
        pcm = semi_robotic_fx(raw, is_short=(name == "vox_eat"))
        pcm_path = PCM_DIR / f"{name}.pcm"
        pcm_path.write_bytes(pcm.tobytes())
        total_bytes += len(pcm)
        entries.append((name, len(pcm), text))
        print(f"  [pcm] {pcm_path.name}: {len(pcm)} bytes ({len(pcm)/SR_OUT:.2f}s) — {text!r}")

    # Generate src/gen_voices.inc (VoiceTable of (addr.l, len.l) + .incbin data)
    lines = [
        "; =============================================================================",
        "; AUTO-GENERATED by scripts/gen_voices.py — 10,387 Hz 8-bit Signed PCM Voices",
        "; =============================================================================",
        "",
        "\t.phrase",
        "VoiceTable::",
        "\tdc.l\t0, 0\t\t\t; ID 0: unused",
    ]
    for idx, (name, length, text) in enumerate(entries, start=1):
        lines.append(f"\tdc.l\t{name}_pcm, {length}\t; ID {idx}: {text}")

    lines.append("")
    for name, length, text in entries:
        lines.append("\t.phrase")
        lines.append(f"{name}_pcm:")
        lines.append(f'\t.incbin\t"assets/voices/{name}.pcm"')
        lines.append("")

    INC_PATH.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"Generated {INC_PATH} (total PCM bank: {total_bytes} bytes = {total_bytes/1024:.1f} KB)")


def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else "all"
    if mode in ("fetch", "all"):
        fetch_raw_mp3s()
    if mode in ("process", "all"):
        process_all()


if __name__ == "__main__":
    main()
