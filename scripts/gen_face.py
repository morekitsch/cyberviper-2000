#!/usr/bin/env python3
"""
Generate 4 overexposed 1990s Cyber-AI female face feature maps (40x60 = 2,400 B each)
for CYBERVIPER 2000's molten lava-lamp morphing oracle!

Encoding per byte (matches Tom GPU Stage 1A 40x60 8x4-px lava grid):
  - 0x00        : Pure molten lava (outside oval face silhouette)
  - bits 6..0   : Target overexposed luminance in $06..$76 (strictly < $78 so bit 7=0 in FB!)
                  $06..$1C = deep dark features (eyes, brows, delicate nose tip, open mouth cavity)
                  $3A..$5C = slim hologram cyan-silver oval contour rim
                  $60..$76 = blazing overexposed CRT white-silver high-key face
  - bit 7 ($80) : Feature tint flag -> 1 = vivid cyber-magenta talking lips ($B0),
                  0 = overexposed white-silver / hologram cyan skin & eyes
"""

import math
import sys
from pathlib import Path
import numpy as np

GRID_W = 40
GRID_H = 60
CELL_W = 8
CELL_H = 4
CX = 160.0
CY = 123.0    # Dead center of inner arena (Y=34..210)
SCALE = 100.0 # Graceful tall oval filling the background lava


def smoothstep(e0: float, e1: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def gauss2d(x: np.ndarray, y: np.ndarray, x0: float, y0: float, sx: float, sy: float) -> np.ndarray:
    return np.exp(-0.5 * (((x - x0) / sx) ** 2 + ((y - y0) / sy) ** 2))


def render_face_frame(mouth_open: float) -> np.ndarray:
    """
    Render one 40x60 byte map at 4x supersampling then downsample cleanly.
    mouth_open: 0.0 (closed), 0.055 (slight), 0.115 (open), 0.185 (wide)
    """
    ss = 2
    W, H = GRID_W * ss, GRID_H * ss
    xs = (np.arange(W) + 0.5) * (CELL_W / ss)
    ys = (np.arange(H) + 0.5) * (CELL_H / ss)
    px, py = np.meshgrid(xs, ys)

    nx = (px - CX) / SCALE
    ny = (py - CY) / SCALE
    ax = np.abs(nx)

    # Subtle jaw drop when mouth opens wide
    jaw_drop = mouth_open * 0.28
    ny_jaw = np.where(ny > 0.36, ny - jaw_drop * smoothstep(0.36, 0.72, ny), ny)

    # 1. Classic sleek slender OVAL female face silhouette (no heavy round halo!)
    # Narrower temples/cheeks (0.68) tapering smoothly into a refined feminine chin
    width_profile = np.where(
        ny_jaw < 0.0,
        0.69 - 0.08 * (ny_jaw ** 2),
        0.69 - 0.25 * smoothstep(0.0, 0.90, ny_jaw) ** 1.45,
    )
    head_r = np.sqrt((ax / np.maximum(width_profile, 0.18)) ** 2 + ((ny_jaw + 0.02) / 0.94) ** 2)

    # Tight silhouette cutoff with only a whisper-thin 1-2 cell hologram rim hugging the oval
    face_core = 1.0 - smoothstep(0.76, 0.94, head_r)
    oval_mask = 1.0 - smoothstep(0.92, 1.04, head_r)

    # 2. High-Key OVEREXPOSED 90s CRT AI Face Lighting!
    # Clean, bright, ethereal overexposed face fading swiftly at the tight oval rim
    lum = 0.88 * face_core + 0.44 * (oval_mask - face_core)
    # Gentle overexposed forehead & cheekbone glow
    lum += 0.12 * gauss2d(nx, ny, 0.0, -0.48, 0.30, 0.22) * face_core
    lum += 0.10 * gauss2d(ax, ny, 0.28, 0.06, 0.16, 0.14) * face_core
    # Soft 90s scanline shimmer right on the thin outer rim only
    rim_zone = np.clip(oval_mask - face_core, 0.0, 1.0)
    lum += 0.06 * np.sin(ny * 28.0) * rim_zone

    # 3. Sleek Arched Feminine Eyebrows (clean, expressive, high-contrast)
    brow_t = np.clip((ax - 0.11) / 0.37, 0.0, 1.0)
    brow_y = -0.32 - 0.070 * np.sin(brow_t * math.pi)
    brow_mask = (
        np.exp(-((ny - brow_y) / 0.030) ** 2)
        * smoothstep(0.09, 0.15, ax)
        * (1.0 - smoothstep(0.44, 0.53, ax))
    )
    lum = lum * (1.0 - 0.90 * brow_mask) + 0.06 * brow_mask

    # 4. Iconic Almond Eyes (dramatic winged upper lashline + glowing cyber-iris!)
    eye_cx = 0.28
    eye_cy = -0.13
    ex = ax - eye_cx
    ey = ny - eye_cy
    ey_tilt = ey + 0.07 * ex
    upper_arc = -0.052 * np.cos(np.clip(ex / 0.17, -1.0, 1.0) * 1.45)
    upper_lash = (
        np.exp(-((ey_tilt - upper_arc) / 0.028) ** 2)
        * smoothstep(-0.18, -0.11, ex)
        * (1.0 - smoothstep(0.14, 0.22, ex))
    )
    almond_r = np.sqrt((ex / 0.16) ** 2 + (ey_tilt / 0.078) ** 2)
    eye_socket = 1.0 - smoothstep(0.68, 1.06, almond_r)
    eye_dark = np.clip(np.maximum(eye_socket * 0.92, upper_lash * 1.0), 0.0, 1.0)
    lum = lum * (1.0 - eye_dark) + 0.05 * eye_dark

    # Piercing luminous overexposed iris glint dead-center in each eye!
    iris = gauss2d(ex, ey, 0.0, 0.0, 0.056, 0.048)
    lum = np.maximum(lum, iris * 0.99)

    # 5. Ultra-Minimalist Overexposed Nose (two tiny delicate nostril accents)
    nostril = gauss2d(ax, ny, 0.066, 0.21, 0.032, 0.022)
    lum = lum * (1.0 - 0.72 * nostril) + 0.16 * (0.72 * nostril)

    # 6. Full Sculpted Talking Cyber-Lips (4 lip-sync frames!)
    mouth_cy = 0.45
    mouth_w = 0.24 - 0.08 * mouth_open
    mx = np.clip(ax / mouth_w, 0.0, 1.5)
    taper = np.sqrt(np.maximum(0.0, 1.0 - mx ** 2))

    cupid = 0.025 * np.exp(-((ax - 0.065) / 0.05) ** 2) - 0.016 * np.exp(-(ax / 0.035) ** 2)
    y_upper_inner = mouth_cy - (0.006 + 0.30 * mouth_open) * taper
    y_upper_outer = y_upper_inner - (0.060 * taper + cupid * taper)
    y_lower_inner = mouth_cy + (0.006 + 0.70 * mouth_open) * taper
    y_lower_outer = y_lower_inner + 0.074 * taper

    in_x = (ax <= mouth_w).astype(np.float32)
    upper_lip = in_x * smoothstep(y_upper_outer - 0.018, y_upper_outer + 0.014, ny) * (1.0 - smoothstep(y_upper_inner - 0.010, y_upper_inner + 0.014, ny))
    lower_lip = in_x * smoothstep(y_lower_inner - 0.014, y_lower_inner + 0.010, ny) * (1.0 - smoothstep(y_lower_outer - 0.014, y_lower_outer + 0.018, ny))
    lip_mask = np.clip(np.maximum(upper_lip, lower_lip), 0.0, 1.0)

    cavity_mask = in_x * smoothstep(y_upper_inner - 0.006, y_upper_inner + 0.010, ny) * (1.0 - smoothstep(y_lower_inner - 0.010, y_lower_inner + 0.006, ny))

    lum = lum * (1.0 - lip_mask) + 0.86 * lip_mask
    cav_strength = 0.98 if mouth_open > 0.01 else 0.72
    lum = lum * (1.0 - cavity_mask * cav_strength) + 0.04 * (cavity_mask * cav_strength)

    # Downsample 2x2 back to exact 40x60 grid
    mask_ds = oval_mask.reshape(GRID_H, ss, GRID_W, ss).mean(axis=(1, 3))
    lum_ds = lum.reshape(GRID_H, ss, GRID_W, ss).mean(axis=(1, 3))
    lip_ds = lip_mask.reshape(GRID_H, ss, GRID_W, ss).mean(axis=(1, 3))
    cav_ds = cavity_mask.reshape(GRID_H, ss, GRID_W, ss).mean(axis=(1, 3))

    active = mask_ds >= 0.35
    l_curved = np.clip((lum_ds - 0.04) / 0.92, 0.0, 1.0)
    y_val = np.clip(np.round(6 + l_curved * 112), 6, 0x76).astype(np.uint8)

    y_val = np.where((cav_ds > 0.25) & (mouth_open > 0.01), np.minimum(y_val, 7), y_val)

    is_lip = (lip_ds > 0.24) & (cav_ds < 0.35)
    encoded = np.where(is_lip, (y_val | 0x80), y_val)
    out = np.where(active, encoded, 0).astype(np.uint8)
    return out


def save_preview_png(frames: list[np.ndarray], out_path: Path):
    """Render a quick visual PNG preview (simulating the actual CRY16 palette!) for inspection."""
    try:
        from PIL import Image
    except ImportError:
        return
    pw, ph = 160, 120
    img = Image.new("RGB", (pw * len(frames), ph), (16, 8, 36))
    pix = img.load()
    for fi, f in enumerate(frames):
        for by in range(GRID_H):
            for bx in range(GRID_W):
                b = int(f[by, bx])
                if b == 0:
                    r, g, bl = 38, 16, 68
                else:
                    y = (b & 0x7F) * 2
                    if b & 0x80:
                        r, g, bl = min(255, int(y * 1.15)), int(y * 0.25), min(255, int(y * 0.95))
                    elif (b & 0x7F) >= 0x5E:
                        r, g, bl = min(255, y), min(255, y), min(255, int(y * 1.05))
                    else:
                        r, g, bl = int(y * 0.35), min(255, int(y * 0.90)), min(255, int(y * 1.08))
                x0 = fi * pw + bx * 4
                y0 = by * 2
                for dy in range(2):
                    for dx in range(4):
                        pix[x0 + dx, y0 + dy] = (r, g, bl)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    img.save(out_path)
    print(f"Saved preview: {out_path}")


def write_inc(frames: list[np.ndarray], inc_path: Path):
    lines = [
        "; =============================================================================",
        "; gen_face.inc — Auto-generated by scripts/gen_face.py (DO NOT EDIT BY HAND)",
        "; 4 Lip-Sync Overexposed 90s Cyber-AI Face Maps (40x60 = 2,400 bytes each)",
        "; =============================================================================",
        "",
        "\t.data",
        "\t.long",
        "FaceMapTable::",
        "\tdc.l\tFaceMap0",
        "\tdc.l\tFaceMap1",
        "\tdc.l\tFaceMap2",
        "\tdc.l\tFaceMap3",
        "",
    ]
    for i, f in enumerate(frames):
        flat = f.flatten()
        lines.append(f"FaceMap{i}::")
        for off in range(0, len(flat), 16):
            chunk = ", ".join(f"${v:02X}" for v in flat[off:off + 16])
            lines.append(f"\tdc.b\t{chunk}")
        lines.append("")
    inc_path.write_text("\n".join(lines) + "\n")
    print(f"Generated {inc_path} ({len(frames)} frames x {GRID_W*GRID_H} B = {len(frames)*GRID_W*GRID_H} B)")


def main():
    out_inc = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("src/gen_face.inc")
    mouth_opens = [0.0, 0.055, 0.115, 0.185]
    frames = [render_face_frame(m) for m in mouth_opens]
    write_inc(frames, out_inc)
    if len(sys.argv) > 2:
        save_preview_png(frames, Path(sys.argv[2]))


if __name__ == "__main__":
    main()
