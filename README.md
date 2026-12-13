# CYBERVIPER 2000 — Atari Jaguar Psychedelic Keypad Snake

<p align="center">
  <img src="assets/media/cyberviper-2000-demo.gif" alt="CYBERVIPER 2000 Gameplay — Title, Molten Lava & AI Oracle, 3D Spacewarp" width="540" />
</p>

<p align="center">
  <a href="https://github.com/morekitsch/cyberviper-2000/releases/latest"><strong>Download Latest ROM (.cof)</strong></a> — runs on BigPEmu (Windows/Linux/macOS), RetroHQ Jaguar GameDrive, and Skunkboard
</p>

A bare-metal **Atari Jaguar** homebrew Snake game written in pure **Motorola 68000 + Tom GPU RISC + Jerry DSP RISC assembly** (`rmac`/`rln`), inspired by classic **Nokia phone keypad Snake**, early-1990s demoscene visuals, *Mondo 2000*, and Jeff Minter's *Tempest 2000*.

## Hardware Architecture
- **Motorola 68000 (13.3 MHz):** Joypad/keypad matrix scanning (`$F14000` with 2-deep turn queue), `36×22` Snake simulation, Wall/Wrap modes, Hyper-Combo (`x1–x8`), turbo flat-2D **Overdrive**, combo-unlocked 3D **Spacewarp** orbital projection, AI lip-sync envelope driver, and transparent CRY16 HUD overlay.
- **Tom GPU (26.6 MHz RISC in `$F03000` 4 KB SRAM) + 64-bit Hardware Blitter + Object Processor:**
  - `320×240` **16-bit CRY** double-buffered renderer packing **4,000 / 4,096 bytes** of Tom GPU local SRAM.
  - Full-screen organic molten **CRY Lava-Lamp** with expanding Manhattan **shockwave ripples**, music-synced ambient raindrops during calm lulls, and an **inner-arena directional liquid snake wake** (walls stay rock-solid static; stationary pickups never trail).
  - **90s Cyber-AI Oracle:** Whenever the semi-robotic female voice speaks, an overexposed white/cyan oval AI face morphs out of the lava at ~65% alpha with **real audio-envelope lip-sync** (`FaceMap0..3`) and dissolves back into the molten fluid when finished.
  - **3D Spacewarp:** Once unlocked at a `3x` combo (toggleable ON/OFF with `[9]`), the entire live 2D arena lifts off the screen onto a **3-axis pivoting 3D perspective monolith** floating over a 3D hyperspace starfield, texture-mapped via the Jaguar's **64-bit Hardware Blitter** (`A1_INC`/`A1_FINC`).
  - 4 psychedelic FX zones (**Neon Echo**, **Acid Plasma**, **Cyber Shear**, **Hyper Warp**), **Melt-O-Vision** liquid screen drip on Game Over, high-contrast black-outlined rainbow snake, and a **128-particle** offscreen comet-streak explosion engine.
  - Separate Object Processor `TRANS` HUD layer so cyberpunk typography stays razor-sharp over warping 2D/3D visuals.
- **Jerry DSP (26.6 MHz RISC in `$F1B000` 8 KB SRAM):**
  - VBL-servoed **20,774 Hz** stereo 5-voice synth with smooth 2-second startup fade-in: **909 kick** (beat-synced to lava & grid pulses), **TB-303 LFO-swept acid bassline**, **LFSR 909 hi-hat/snare**, **rave arp + priority game SFX** (including combo-pitched pickup pings), and a **Voice 4 10,387→20,774 Hz 2× linear-interpolated PCM vocal streamer** featuring 7 semi-robotic 1992-style female voice samples (*"Jack in."*, *"Yes."*, *"Hyper combo."*, *"Zone shift."*, *"Overdrive."*, *"Spacewarp!"*, *"System meltdown."*).

## Quick Start (Linux)
```bash
# 1. Build assembler/linker & install native Linux BigPEmu into tools/
make tools
make emu

# 2. Build & verify ROM (build/cyberviper.cof)
make verify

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
| **Toggle 3D Spacewarp ON / OFF** | `9` | — |
| **Toggle Audio Mute** | `1` | — |

### Binding the Keypad in BigPEmu
1. Launch `make run` and press **ESC** to open BigPEmu's menu.
2. Go to **Input → Input Device 1 → Configure**.
3. Bind **Pad 2 / 4 / 6 / 8** to your preferred Nokia-style keys (e.g., PC Numpad `8/4/6/2` or top-row `2/4/6/8`, plus **Pad 0**, **Pad 5**, **Pad \***, **Pad #**, **Pad 9**, and **Pad 1**), and optionally **D-Pad + A/B/C/Option/Pause** to Arrow keys / `Z`/`X`/`C`/`Tab`/`P`.
4. Return to the game and press **`0`** (or **`A`**) to jack in!

## Credits
- **Original Concept:** [u/Osprey_Shower](https://www.reddit.com/user/Osprey_Shower/) on [r/thisweekinretro](https://www.reddit.com/r/thisweekinretro/) — *"A Nokia snake game for the Atari Jaguar. It could make good use of the telephone style number pad."*
- **Design & Direction:** [morekitsch](https://github.com/morekitsch)
- **Co-Author / Bare-Metal Assembly & Audio/FX Engineering:** Antigravity (Google DeepMind)

