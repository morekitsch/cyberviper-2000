# CYBERVIPER 2000 — Atari Jaguar Psychedelic Keypad Snake

A bare-metal **Atari Jaguar** homebrew Snake game written in pure **Motorola 68000 + Tom GPU RISC + Jerry DSP RISC assembly** (`rmac`/`rln`), inspired by classic **Nokia phone keypad Snake**, early-1990s demoscene visuals, *Mondo 2000*, and Jeff Minter's *Tempest 2000*.

## Hardware Architecture
- **Motorola 68000 (13.3 MHz):** Joypad/keypad matrix scanning (`$F14000` with 2-deep turn queue), 36×24 Snake simulation, Wall/Wrap modes, Hyper-Combo & Overdrive progression, and transparent CRY16 HUD overlay.
- **Tom GPU (26.6 MHz RISC in `$F03000` 4 KB SRAM) + Object Processor:**
  - `320×240` **16-bit CRY** double-buffered ping-pong feedback renderer at 60 FPS.
  - 4 psychedelic FX zones: **Neon Echo** (radial tunnel zoom), **Acid Plasma** (dual-sine CRY aurora + feedback), **Cyber Shear** (demoscene raster wobble), **Hyper Warp** (long-persistence overdrive tunnel), plus **Melt-O-Vision** liquid screen drip on Game Over.
  - Flowing CRY rainbow beveled snake, pulsing neon food & Overdrive orbs, beat-synced neon grid, and a **128-particle** comet burst engine.
  - Separate OP `TRANS` HUD bitmap layer so cyberpunk typography stays razor-sharp over warping visuals.
- **Jerry DSP (26.6 MHz RISC in `$F1B000` 8 KB SRAM):**
  - 24.44 kHz stereo I2S interrupt-driven 4-voice procedural 90s acid/rave synth (**909 kick** synced to visual grid pulses, **TB-303 LFO-swept acid bassline**, **LFSR 909 hi-hat/snare**, **rave arp + game SFX**).

## Quick Start (Linux)
```bash
# 1. Build tools & emulator (already installed in tools/ if you ran setup)
make tools
make emu

# 2. Build & verify ROM (build/cyberviper.cof)
make
python3 scripts/verify_rom.py

# 3. Launch in native Linux BigPEmu
make run
```

## Controls (Nokia Keypad + Jaguar Controller)

| Action | Jaguar Keypad (Primary) | Jaguar D-Pad / Buttons |
| :--- | :--- | :--- |
| **Up / Down / Left / Right** | `2` / `8` / `4` / `6` | D-Pad Up / Down / Left / Right |
| **Start / Restart** | `0` | `A` or `B` |
| **Pause / Resume** | `5` | `Pause` |
| **Toggle Wall / Wrap Mode** *(Title)* | `*` | `Option` |
| **Cycle Visual FX Zone** | `#` | `C` |
| **Toggle Audio Mute** | `1` | — |

### Binding the Keypad in BigPEmu
1. Launch `make run` and press **ESC** to open BigPEmu's menu.
2. Go to **Input → Input Device 1 → Configure**.
3. Bind **Pad 2 / 4 / 6 / 8** to your preferred Nokia-style keys (e.g., PC Numpad `8/4/6/2` or top-row `2/4/6/8`, plus **Pad 0**, **Pad 5**, **Pad \***, **Pad #**, and **Pad 1**), and optionally **D-Pad + A/B/C/Option/Pause** to Arrow keys / `Z`/`X`/`C`/`Tab`/`P`.
4. Return to the game and press **`0`** (or **`A`**) to jack in!
