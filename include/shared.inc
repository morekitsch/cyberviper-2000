; =============================================================================
; shared.inc — CYBERVIPER 2000 Memory Map, Constants & Shared Struct Layouts
; =============================================================================

; --- Screen & Playfield Geometry ---
SCR_W           EQU     320
SCR_H           EQU     240
SCR_STRIDE      EQU     640             ; 320 * 2 bytes per scanline
SCR_PHRASES     EQU     80              ; 640 / 8 phrases per scanline
SCR_BYTES       EQU     153600          ; 320 * 240 * 2

GRID_W          EQU     36              ; 36 cells wide (288 px)
GRID_H          EQU     22              ; 22 cells tall (176 px) — full NTSC safe area!
CELL_SIZE       EQU     8               ; 8x8 pixels per cell
ARENA_X         EQU     16              ; Left pixel X of playfield
ARENA_Y         EQU     34              ; Top pixel Y of playfield (bottom border at Y=210)
ARENA_W         EQU     288             ; 36 * 8
ARENA_H         EQU     176             ; 22 * 8
MAX_SNAKE       EQU     512             ; Ring buffer capacity (power of 2!)
SNAKE_MASK      EQU     511

; --- Fixed DRAM Buffer Addresses (strictly phrase / 64KB aligned) ---
OP_LIST_A       EQU     $040000         ; Active OP List Buffer A (64 bytes)
OP_LIST_B       EQU     $040100         ; Active OP List Buffer B (64 bytes)
OP_TEMPLATE     EQU     $040200         ; Clean OP List Template (copied each VBL)

SHARED_BASE     EQU     $041000         ; Shared Multi-Processor Mailboxes & Pools
GPU_CMD         EQU     $041000         ; 68000 -> Tom GPU Command Block (64 bytes)
DSP_CMD         EQU     $041040         ; 68000 <-> Jerry DSP Mailbox in DRAM (64 bytes)
GPU_EXT         EQU     $041080         ; Extended GPU Chaos/Shockwave Block (32 bytes)
GPU_3D          EQU     $0410A0         ; 68000 -> Tom GPU 3D Overdrive Plane Block (96 bytes)
SNAKE_RING      EQU     $042000         ; 512 x 2 bytes (x.b, y.b) = 1024 bytes
PARTICLE_POOL   EQU     $043000         ; 128 x 16 bytes = 2048 bytes
SCAN_TABLE      EQU     $044000         ; 240 x 32-byte 3D perspective scanline edge table

FB_A            EQU     $060000         ; Framebuffer A (320x240 CRY16 = $25800)
FB_B            EQU     $0A0000         ; Framebuffer B (320x240 CRY16 = $25800)
HUD_FB          EQU     $0E0000         ; Transparent HUD Overlay (320x240 CRY16)
FB_3D_A         EQU     $120000         ; 3D Warped Output Buffer A (320x240 CRY16)
FB_3D_B         EQU     $160000         ; 3D Warped Output Buffer B (320x240 CRY16)

; --- Game States ---
STATE_TITLE     EQU     0
STATE_PLAYING   EQU     1
STATE_PAUSED    EQU     2
STATE_MELT_OVER EQU     3

; --- Directions ---
DIR_UP          EQU     0
DIR_RIGHT       EQU     1
DIR_DOWN        EQU     2
DIR_LEFT        EQU     3

; --- Modes ---
MODE_WALL       EQU     0               ; Classic wall-crash
MODE_WRAP       EQU     1               ; Toroidal wrap-around

; --- Visual FX Zones ---
FX_NEON_ECHO    EQU     0               ; Radial zoom feedback & glowing trails
FX_ACID_PLASMA  EQU     1               ; Dual-sine CRY plasma + soft feedback
FX_CYBER_SHEAR  EQU     2               ; Sinusoidal raster wobble + hue rotate
FX_HYPER_WARP   EQU     3               ; Intense radial tunnel + chroma spin

; --- Joypad 32-bit Bit Positions (Port 1) ---
; Row 0 ($81FE): Pause, A, Up, Down, Left, Right
JOY_PAUSE       EQU     0
JOY_A           EQU     1
JOY_UP          EQU     2
JOY_DOWN        EQU     3
JOY_LEFT        EQU     4
JOY_RIGHT       EQU     5
; Row 1 ($81FD): B, *, 7, 4, 1
JOY_B           EQU     6
JOY_STAR        EQU     7
JOY_7           EQU     8
JOY_4           EQU     9
JOY_1           EQU     10
; Row 2 ($81FB): C, 0, 8, 5, 2
JOY_C           EQU     11
JOY_0           EQU     12
JOY_8           EQU     13
JOY_5           EQU     14
JOY_2           EQU     15
; Row 3 ($81F7): Option, #, 9, 6, 3
JOY_OPTION      EQU     16
JOY_HASH        EQU     17
JOY_9           EQU     18
JOY_6           EQU     19
JOY_3           EQU     20

; --- GPU_CMD Block Offsets ($021000, all 32-bit aligned for RISC) ---
GCMD_SRC_FB     EQU     0               ; .l Source framebuffer (previous frame)
GCMD_DST_FB     EQU     4               ; .l Destination framebuffer (render target)
GCMD_FRAME      EQU     8               ; .l Frame counter
GCMD_STATE      EQU     12              ; .l Game state (0..3)
GCMD_FX_MODE    EQU     16              ; .l Active FX zone (0..3)
GCMD_FEVER      EQU     20              ; .l Fever/overdrive timer (0..300)
GCMD_BEAT       EQU     24              ; .l Beat pulse brightness (0..255)
GCMD_SNAKE_HEAD EQU     28              ; .l Ring index of snake head (0..511)
GCMD_SNAKE_LEN  EQU     32              ; .l Snake segment count
GCMD_SNAKE_DIR  EQU     36              ; .l Snake facing direction (0..3)
GCMD_FOOD_XY    EQU     40              ; .l (food_x << 16) | food_y
GCMD_BONUS_XY   EQU     44              ; .l (bonus_x << 16) | bonus_y (-1 if inactive)
GCMD_SPAWN_REQ  EQU     48              ; .l Particle burst count to spawn (cleared by GPU)
GCMD_SPAWN_XY   EQU     52              ; .l (px << 16) | py screen coords for burst
GCMD_SPAWN_COL  EQU     56              ; .l Base CRY chroma byte for burst
GCMD_DONE       EQU     60              ; .l 1 = GPU finished frame, 0 = busy

; --- GPU_EXT Block Offsets ($041080, 32-bit aligned for RISC) ---
GEXT_RIPPLE_R   EQU     0               ; .l Expanding shockwave radius (0 = inactive, 1..380)
GEXT_RIPPLE_XY  EQU     4               ; .l (cx << 16) | cy center of shockwave ripple
GEXT_RIPPLE_W   EQU     8               ; .l Ring thickness (14..32 based on combo/overdrive)
GEXT_RIPPLE_COL EQU     12              ; .l Hue twist offset for shockwave ripple
GEXT_COMBO      EQU     16              ; .l Current combo multiplier (1..8, drives chaos!)
GEXT_FACE_PTR   EQU     20              ; .l Pointer to active 40x60 AI face lip-sync frame
GEXT_FACE_AMT   EQU     24              ; .l Smooth lava-to-face morph weight (0..255)

; --- GPU_3D Block Offsets ($0410A0, all 32-bit aligned for RISC) ---
G3D_ACTIVE      EQU     0               ; .l 0 = flat 2D, 1 = render 3D tilted plane
G3D_OUT_FB      EQU     4               ; .l Output 3D framebuffer (FB_3D_A or FB_3D_B)
G3D_TILT        EQU     8               ; .l Smooth tilt factor (0..256)
G3D_STAR_Z      EQU     12              ; .l Hyperspace starfield Z phase
; Projected 3D plane vertices V0(TL), V1(TR), V2(BR), V3(BL): 4 longs each:
;   +0: sx (signed int), +4: sy (signed int), +8: w (2^22 / Z_3d), +12: (u<<16)|v
G3D_V0          EQU     16
G3D_V1          EQU     32
G3D_V2          EQU     48
G3D_V3          EQU     64

; --- DSP_CMD Block Offsets ($021040, all 32-bit aligned for RISC) ---
DCMD_SFX_ID     EQU     0               ; .l SFX trigger (1=turn, 2=eat, 3=overdrive, 4=crash)
DCMD_SFX_PARAM  EQU     4               ; .l Extra param (e.g. combo multiplier)
DCMD_INTENSITY  EQU     8               ; .l Music intensity (0..3)
DCMD_PLAYING    EQU     12              ; .l 1 = full beat, 0 = title chill pulse
DCMD_MUTE       EQU     16              ; .l 1 = muted, 0 = unmuted
DCMD_BEAT_PULSE EQU     20              ; .l Written by DSP (255 on kick hit, decays)
DCMD_STEP       EQU     24              ; .l Current sequencer step (0..15)
DCMD_ALIVE      EQU     28              ; .l Heartbeat counter incremented by DSP
DCMD_VOX_PTR    EQU     32              ; .l PCM sample start address in DRAM
DCMD_VOX_LEN    EQU     36              ; .l PCM sample byte length (nonzero triggers playback)
DCMD_PACE       EQU     40              ; .l Auto-calibrated DSP wait count (VBL servo -> 20,774 Hz)
DCMD_VOL        EQU     44              ; .l Master volume fade-in (0..256, 256=100%)
DCMD_VOX_ENV    EQU     48              ; .l Written by DSP: 0=silent, $100|amp(0..127)=speaking!

; --- Semi-Robotic Female Voice Sample IDs (VoiceTable indices) ---
VOX_NONE        EQU     0
VOX_JACKIN      EQU     1               ; "Jack in."
VOX_EAT         EQU     2               ; "Yes."
VOX_COMBO       EQU     3               ; "Hyper combo."
VOX_ZONE        EQU     4               ; "Zone shift."
VOX_OVERDRIVE   EQU     5               ; "Overdrive."
VOX_MELTDOWN    EQU     6               ; "System meltdown."
VOX_SPACEWARP   EQU     7               ; "Spacewarp!"

; --- SFX IDs ---
SFX_NONE        EQU     0
SFX_TURN        EQU     1
SFX_EAT         EQU     2
SFX_OVERDRIVE   EQU     3
SFX_CRASH       EQU     4

; --- Particle Struct (16 bytes each, 128 entries at PARTICLE_POOL) ---
; +0:  x (16.16 signed? Wait: 8.8 fixed point in 16-bit word -> .w x, .w y, .w vx, .w vy, .w life, .w chroma, .w bright, .w pad)
; Using 32-bit longs makes Tom GPU RISC loads/stores super clean (4 longs = 16 bytes):
; +0:  .l x (16.16 fixed point)
; +4:  .l y (16.16 fixed point)
; +8:  .l (vx.w << 16) | (vy.w & $FFFF)   [signed 8.8 velocities!]
; +12: .l (life.w << 16) | (chroma.b << 8) | bright.b
PART_COUNT      EQU     128
PART_SIZE       EQU     16

; --- Handy CRY16 Colors (Exact Jaguar 16x16 CRY Plane) ---
CRY_BLACK       EQU     $0000
CRY_WHITE       EQU     $88FF
CRY_SILVER      EQU     $88B0
CRY_MAGENTA     EQU     $80FF
CRY_HOTPINK     EQU     $B0FF
CRY_CYAN        EQU     $08FF
CRY_BLUE        EQU     $00FF
CRY_LIME        EQU     $8FFF
CRY_GREEN       EQU     $0FFF
CRY_YELLOW      EQU     $FFFF
CRY_ORANGE      EQU     $F8FF
CRY_RED         EQU     $F0FF
CRY_VIOLET      EQU     $40FF
