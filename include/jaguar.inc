; =============================================================================
; jaguar.inc — Atari Jaguar Hardware Register Definitions (Tom & Jerry)
; =============================================================================

; --- System & Interrupts ---
LEVEL0      EQU     $000100         ; 68000 Vector 64: Tom/Jerry Interrupt

; --- Tom Base ($F00000) ---
TOM_BASE    EQU     $F00000
MEMCON1     EQU     $F00000
MEMCON2     EQU     $F00002
HC          EQU     $F00004         ; Horizontal Count
VC          EQU     $F00006         ; Vertical Count
LPH         EQU     $F00008
LPV         EQU     $F0000A
OB0         EQU     $F00010         ; Current Object Phrase
OB1         EQU     $F00012
OB2         EQU     $F00014
OB3         EQU     $F00016
OLP         EQU     $F00020         ; Object List Pointer (word-swapped!)
OLPLO       EQU     $F00020
OLPHI       EQU     $F00022
OBF         EQU     $F00026         ; Object Processor Flag
VMODE       EQU     $F00028         ; Video Mode Register
BORD1       EQU     $F0002A         ; Border Color (Red/Green)
BORD2       EQU     $F0002C         ; Border Color (Blue)
HP          EQU     $F0002E         ; Horizontal Period
HBB         EQU     $F00030         ; Horizontal Blank Begin
HBE         EQU     $F00032         ; Horizontal Blank End
HS          EQU     $F00034         ; Horizontal Sync
HVS         EQU     $F00036         ; Horizontal Vertical Sync
HDB1        EQU     $F00038         ; Horizontal Display Begin 1
HDB2        EQU     $F0003A         ; Horizontal Display Begin 2
HDE         EQU     $F0003C         ; Horizontal Display End
VP          EQU     $F0003E         ; Vertical Period
VBB         EQU     $F00040         ; Vertical Blank Begin
VBE         EQU     $F00042         ; Vertical Blank End
VS          EQU     $F00044         ; Vertical Sync
VDB         EQU     $F00046         ; Vertical Display Begin
VDE         EQU     $F00048         ; Vertical Display End
VEB         EQU     $F0004A
VEE         EQU     $F0004C
VI          EQU     $F0004E         ; Vertical Interrupt Line (must be odd)
PIT0        EQU     $F00050
PIT1        EQU     $F00052
HEQ         EQU     $F00054
BG          EQU     $F00058         ; Background Color (16-bit CRY/RGB)
INT1        EQU     $F000E0         ; CPU Interrupt Control
INT2        EQU     $F000E2         ; CPU Interrupt Resume
CLUT        EQU     $F00400         ; 256-entry 16-bit Color Lookup Table

; --- Video Constants (320x240 16-bit CRY) ---
VMODE_CRY16 EQU     $06C1           ; PWIDTH=4, BGEN=1, CSYNC=1, CRY16, VIDEN=1
NTSC_WIDTH  EQU     1409
NTSC_HMID   EQU     823
NTSC_VMID   EQU     266
PAL_WIDTH   EQU     1381
PAL_HMID    EQU     843
PAL_VMID    EQU     322

; --- Tom GPU ($F02100) & 4 KB Local SRAM ($F03000) ---
G_FLAGS     EQU     $F02100
G_MTXC      EQU     $F02104
G_MTXA      EQU     $F02108
G_END       EQU     $F0210C
G_PC        EQU     $F02110
G_CTRL      EQU     $F02114
G_HIDATA    EQU     $F02118
G_REMAIN    EQU     $F0211C
G_DIVCTRL   EQU     $F0211C
G_RAM       EQU     $F03000
G_ENDRAM    EQU     $F04000

; --- Tom Blitter ($F02200) ---
A1_BASE     EQU     $F02200
A1_FLAGS    EQU     $F02204
A1_CLIP     EQU     $F02208
A1_PIXEL    EQU     $F0220C
A1_STEP     EQU     $F02210
A1_FSTEP    EQU     $F02214
A1_FPIXEL   EQU     $F02218
A1_INC      EQU     $F0221C
A1_FINC     EQU     $F02220
A2_BASE     EQU     $F02224
A2_FLAGS    EQU     $F02228
A2_MASK     EQU     $F0222C
A2_PIXEL    EQU     $F02230
A2_STEP     EQU     $F02234
B_CMD       EQU     $F02238
B_COUNT     EQU     $F0223C
B_SRCD      EQU     $F02240
B_DSTD      EQU     $F02248
B_DSTZ      EQU     $F02250
B_SRCZ1     EQU     $F02258
B_SRCZ2     EQU     $F02260
B_PATD      EQU     $F02268
B_IINC      EQU     $F02270
B_ZINC      EQU     $F02274
B_STOP      EQU     $F02278
B_I3        EQU     $F0227C
B_I2        EQU     $F02280
B_I1        EQU     $F02284
B_I0        EQU     $F02288

; --- Jerry Base ($F10000) ---
JPIT1       EQU     $F10000
JPIT2       EQU     $F10002
JPIT3       EQU     $F10004
JPIT4       EQU     $F10006
CLK1        EQU     $F10010
CLK2        EQU     $F10012
CLK3        EQU     $F10014
J_INT       EQU     $F10020
JOYSTICK    EQU     $F14000         ; Joypad matrix select / read (bit 8 = audio unmute!)
JOYBUTS     EQU     $F14002         ; Joypad buttons + CONFIG (bit 4: 1=NTSC, 0=PAL)
CONFIG      EQU     $F14002

; --- Jerry DSP ($F1A100) & 8 KB Local SRAM ($F1B000) ---
D_FLAGS     EQU     $F1A100
D_MTXC      EQU     $F1A104
D_MTXA      EQU     $F1A108
D_END       EQU     $F1A10C
D_PC        EQU     $F1A110
D_CTRL      EQU     $F1A114
D_MOD       EQU     $F1A118
D_REMAIN    EQU     $F1A11C
D_DIVCTRL   EQU     $F1A11C
LTXD        EQU     $F1A148         ; I2S Left DAC (32-bit write)
RTXD        EQU     $F1A14C         ; I2S Right DAC (32-bit write)
SCLK        EQU     $F1A150         ; I2S Serial Clock Divider
SMODE       EQU     $F1A154         ; I2S Serial Mode
D_RAM       EQU     $F1B000
D_ENDRAM    EQU     $F1D000
