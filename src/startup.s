; =============================================================================
; startup.s — CYBERVIPER 2000 Bare-Metal Boot, Video/OP Init & Main Loop
; =============================================================================

	.include "jaguar.inc"
	.include "shared.inc"

	.extern Input_Init
	.extern Input_Poll
	.extern Game_Init
	.extern Game_Update
	.extern Hud_Init
	.extern Hud_Update
	.extern GPU_CodeStart
	.extern GPU_CodeEnd
	.extern GPU_Entry
	.extern DSP_CodeStart
	.extern DSP_CodeEnd
	.extern DSP_Entry

	.text

; =============================================================================
; Entry Point ($004000)
; =============================================================================
Start::
	move.w	#$2700,sr		; Disable interrupts during hardware init
	lea	$003FF0,a7		; Supervisor stack below code

	; Stop GPU & DSP safely before touching memory/registers
	moveq	#0,d0
	move.l	d0,G_CTRL
	move.l	d0,D_CTRL
	move.w	d0,INT1
	move.w	#$FFFF,VI		; Disable VI until OP list is ready
	move.w	#$81FE,JOYSTICK		; Enable joypad & UNMUTE audio (bit 8=1)

	; Clear shared memory, framebuffers, HUD, and particle pool
	bsr	ClearMemory

	; Configure Video Timing (auto-detect NTSC/PAL) & CRY16 320x240
	bsr	InitVideo

	; Build clean Object Processor list template & point OLP at it
	bsr	InitObjectList

	; Load Tom GPU FX kernel into $F03000 (4 KB local SRAM)
	bsr	LoadGPU

	; Load Jerry DSP Audio Engine into $F1B000 (8 KB local SRAM) & start it
	bsr	LoadAndStartDSP

	; Initialize game subsystems
	bsr	Input_Init
	bsr	Game_Init
	bsr	Hud_Init

	; Snapshot DSP heartbeat right before enabling VI so servo locks immediately!
	move.l	DSP_CMD+DCMD_ALIVE,dsp_prev_alive
	move.w	#1,dsp_servo_armed

	; Install VBL ISR at Level 0 ($000100) and enable Video Interrupt
	move.l	#VBL_ISR,LEVEL0
	move.w	vbl_vi_line,VI
	move.w	#$0101,INT1		; Clear & enable VI
	move.w	#$0000,INT2
	move.w	#$2000,sr		; Enable 68000 interrupts

	; Kick off first GPU frame immediately
	bsr	LaunchGPUFrame

; =============================================================================
; Main 60 FPS Loop
; =============================================================================
MainLoop:
	; Wait for next VBL tick (68000 sleeps -> leaves 64-bit bus free for Tom GPU!)
	move.w	vbl_flag,d0
.wait_vbl:
	stop	#$2000
	cmp.w	vbl_flag,d0
	beq.s	.wait_vbl

	; Ensure Tom GPU finished previous backbuffer before swapping
	lea	GPU_CMD,a0
.wait_gpu:
	tst.l	GCMD_DONE(a0)
	beq.s	.wait_gpu

	; Swap front/back framebuffers cleanly!
	bsr	SwapBuffers

	; Poll Jaguar Keypad + D-Pad
	bsr	Input_Poll

	; Step Snake game logic, collisions, combos, particles, audio triggers
	bsr	Game_Update

	; Update transparent HUD overlay if dirty
	bsr	Hud_Update

	; Sync beat pulse from Jerry DSP mailbox into GPU command block
	lea	DSP_CMD,a1
	move.l	DCMD_BEAT_PULSE(a1),d0
	lea	GPU_CMD,a0
	move.l	d0,GCMD_BEAT(a0)
	; Decay beat pulse slightly on 68k side if DSP hasn't pulsed
	cmp.l	#12,d0
	bls.s	.zero_beat
	sub.l	#12,d0
	move.l	d0,DCMD_BEAT_PULSE(a1)
	bra.s	.kick_gpu
.zero_beat:
	clr.l	DCMD_BEAT_PULSE(a1)

.kick_gpu:
	; Launch Tom GPU to render next backbuffer from previous frontbuffer
	bsr	LaunchGPUFrame

	bra	MainLoop

; =============================================================================
; VBL_ISR — Rebuilds active OP list from clean template & swaps OLP
; =============================================================================
VBL_ISR:
	movem.l	d0-d3/a0-a1,-(a7)

	; Copy 64-byte OP template -> active OP buffer (OP mutates list every scanline!)
	lea	OP_TEMPLATE,a0
	move.l	active_op_buf,a1
	moveq	#15,d0			; 16 longs = 64 bytes
.copy_op:
	move.l	(a0)+,(a1)+
	dbra	d0,.copy_op

	; Program OLP (word-swapped!)
	move.l	active_op_buf,d0
	swap	d0
	move.l	d0,OLP

	addq.w	#1,vbl_flag
	addq.l	#1,frame_counter

	; --- Smooth 2-second startup fade-in (silent first ~0.6s while servo locks!) ---
	move.l	frame_counter,d0
	cmp.l	#36,d0
	ble.s	.chk_servo
	lea	DSP_CMD,a1
	move.l	DCMD_VOL(a1),d1
	cmp.l	#256,d1
	bge.s	.chk_servo
	addq.l	#3,d1			; 0 -> 256 over ~85 VBLs (~1.4s fade -> full @ ~2.0s!)
	cmp.l	#256,d1
	ble.s	.vol_ok
	move.l	#256,d1
.vol_ok:
	move.l	d1,DCMD_VOL(a1)

.chk_servo:
	; --- Exact 60/50 Hz VBL Closed-Loop Sample Rate Servo (runs every 32 VBLs!) ---
	move.l	frame_counter,d0
	and.l	#$1F,d0
	bne.s	.vbl_done
	lea	DSP_CMD,a1
	move.l	DCMD_ALIVE(a1),d1
	move.l	d1,d2
	sub.l	dsp_prev_alive,d2	; d2 = 64-sample blocks in exact 32 VBLs
	move.l	d1,dsp_prev_alive
	tst.w	dsp_servo_armed
	bne.s	.do_servo
	move.w	#1,dsp_servo_armed
	bra.s	.vbl_done
.do_servo:
	move.l	dsp_target_blks,d3	; 87 (NTSC 60Hz) or 104 (PAL 50Hz) -> 20,774 Hz
	sub.l	d3,d2			; err = actual - target (+ = too fast, - = too slow)
	; +/-1 block deadband eliminates steady-state quantization wobble!
	cmp.l	#1,d2
	ble.s	.chk_neg
	cmp.l	#6,d2			; Large error -> full step; small -> gentle 0.5x
	bge.s	.apply_err
	asr.l	#1,d2
	bra.s	.apply_err
.chk_neg:
	cmp.l	#-1,d2
	bge.s	.vbl_done
	cmp.l	#-6,d2
	ble.s	.apply_err
	asr.l	#1,d2
.apply_err:
	move.l	DCMD_PACE(a1),d0
	add.l	d2,d0
	cmp.l	#140,d0
	bge.s	.p_hi
	move.l	#140,d0
.p_hi:	cmp.l	#300,d0
	ble.s	.p_set
	move.l	#300,d0
.p_set:	move.l	d0,DCMD_PACE(a1)

.vbl_done:
	move.w	#$0101,INT1		; Acknowledge VI & keep VI enabled
	move.w	#$0000,INT2		; Resume Object Processor
	movem.l	(a7)+,d0-d3/a0-a1
	rte

; =============================================================================
; SwapBuffers — Flip display_fb / render_fb and patch OP template DATA pointer
; =============================================================================
SwapBuffers:
	; Flip 2D simulation buffers (src = just-finished 2D frame, dst = next 2D backbuffer)
	move.l	display_fb,d0
	move.l	render_fb,d1
	move.l	d1,display_fb
	move.l	d0,render_fb

	; Flip 3D output buffers (fb3d_disp = just-finished 3D frame, fb3d_ren = next 3D target)
	move.l	fb3d_disp,d2
	move.l	fb3d_ren,d3
	move.l	d3,fb3d_disp
	move.l	d2,fb3d_ren

	; If the finished GPU frame rendered the 3D plane, present fb3d_disp; else present 2D display_fb!
	tst.w	last_gpu_3d
	beq.s	.show_2d
	move.l	d3,d1			; Present 3D warped framebuffer
.show_2d:
	; Patch Bitmap Object 0 DATA field in OP_TEMPLATE (offset +16 after 2 branch objs)
	; Mask out old DATA bits ($FFFFF800) and OR in new (presented_fb << 8).
	lea	OP_TEMPLATE+16,a0
	move.l	(a0),d2
	and.l	#$000007FF,d2		; Preserve upper LINK bits (bits 10..0 of long 0)
	lsl.l	#8,d1			; fb << 8 aligns bits 23..3 to bits 31..11
	or.l	d1,d2
	move.l	d2,(a0)

	; Update GPU_CMD src/dst pointers: src = displayed 2D, dst = next 2D backbuffer
	lea	GPU_CMD,a0
	move.l	display_fb,GCMD_SRC_FB(a0)
	move.l	render_fb,GCMD_DST_FB(a0)
	move.l	frame_counter,GCMD_FRAME(a0)

	; Update GPU_3D output target for next frame
	move.l	fb3d_ren,GPU_3D+G3D_OUT_FB
	rts

; =============================================================================
; LaunchGPUFrame — Start Tom GPU kernel at GPU_Entry in $F03000 SRAM
; =============================================================================
LaunchGPUFrame:
	; Remember whether this GPU pass will produce a 3D frame in fb3d_ren
	move.l	GPU_3D+G3D_ACTIVE,d0
	move.w	d0,last_gpu_3d
	lea	GPU_CMD,a0
	clr.l	GCMD_DONE(a0)
	move.l	#GPU_Entry,G_PC
	move.l	#1,G_CTRL		; GPUGO = 1
	rts

; =============================================================================
; ClearMemory — Zero DRAM work regions ($020000-$023FFF, FB_A, FB_B, HUD_FB)
; =============================================================================
ClearMemory:
	; Clear OP lists, shared blocks, snake ring, particles ($020000..$023FFF)
	lea	OP_LIST_A,a0
	move.w	#(($4000)/4)-1,d0
	moveq	#0,d1
.clr_work:
	move.l	d1,(a0)+
	dbra	d0,.clr_work

	; Clear FB_A, FB_B, HUD_FB, FB_3D_A, FB_3D_B (each 153600 bytes = 38400 longs)
	lea	FB_A,a0
	bsr	ClearFB
	lea	FB_B,a0
	bsr	ClearFB
	lea	HUD_FB,a0
	bsr	ClearFB
	lea	FB_3D_A,a0
	bsr	ClearFB
	lea	FB_3D_B,a0
	bsr	ClearFB

	move.l	#FB_A,display_fb
	move.l	#FB_B,render_fb
	move.l	#FB_3D_A,fb3d_disp
	move.l	#FB_3D_B,fb3d_ren
	clr.w	last_gpu_3d
	move.l	#OP_LIST_A,active_op_buf

	; Initialize GPU_CMD & GPU_3D framebuffer pointers BEFORE first LaunchGPUFrame!
	lea	GPU_CMD,a0
	move.l	#FB_A,GCMD_SRC_FB(a0)
	move.l	#FB_B,GCMD_DST_FB(a0)
	move.l	#FB_3D_B,GPU_3D+G3D_OUT_FB
	clr.l	GPU_3D+G3D_ACTIVE
	rts

ClearFB:
	move.l	#(SCR_BYTES/4)-1,d0
	moveq	#0,d1
.loop:
	move.l	d1,(a0)+
	subq.l	#1,d0
	bpl.s	.loop
	rts

; =============================================================================
; InitVideo — Configure 320x240 CRY16 NTSC/PAL Timings
; =============================================================================
InitVideo:
	move.w	CONFIG,d0
	btst	#4,d0			; Bit 4: 1 = NTSC, 0 = PAL
	beq.s	.is_pal

	; --- NTSC (60 Hz) ---
	move.w	#NTSC_WIDTH,d1
	move.w	#NTSC_HMID,d2
	move.w	#NTSC_VMID,d3
	move.l	#87,dsp_target_blks	; 20,774 Hz * (32/60) / 128 = 86.56 blocks
	bra.s	.set_timing

.is_pal:
	; --- PAL (50 Hz) ---
	move.w	#PAL_WIDTH,d1
	move.w	#PAL_HMID,d2
	move.w	#PAL_VMID,d3
	move.l	#104,dsp_target_blks	; 20,774 Hz * (32/50) / 128 = 103.87 blocks

.set_timing:
	; HDE = ((width >> 1) - 1) | $400
	move.w	d1,d0
	lsr.w	#1,d0
	subq.w	#1,d0
	or.w	#$0400,d0
	move.w	d0,HDE

	; HDB1 = HDB2 = (hmid - (width >> 1)) + 4
	move.w	d1,d0
	lsr.w	#1,d0
	sub.w	d0,d2
	addq.w	#4,d2
	move.w	d2,HDB1
	move.w	d2,HDB2

	; VDB = vmid - 240, VDE = vmid + 240 (480 half-lines = 240 scanlines)
	move.w	d3,d0
	sub.w	#SCR_H,d0
	move.w	d0,vdb_line
	move.w	d0,VDB

	move.w	d3,d1
	add.w	#SCR_H,d1
	move.w	d1,vde_line
	move.w	d1,VDE

	; VI must be odd (VDE | 1)
	or.w	#1,d1
	move.w	d1,vbl_vi_line

	; Pure black background & border
	move.w	#$0000,BG
	move.w	#$0000,BORD1
	move.w	#$0000,BORD2

	; Enable 16-bit CRY, 320px width (PWIDTH=4), BGEN=1, CSYNC=1, VIDEN=1
	move.w	#VMODE_CRY16,VMODE
	rts

; =============================================================================
; InitObjectList — Build 64-byte OP Template at OP_TEMPLATE ($020200)
; Layout at OP_LIST_A ($020000) when copied:
;   +00 (8B):  Branch to STOP if VC < VDB
;   +08 (8B):  Branch to STOP if VC > VDE
;   +16 (16B): Bitmap Object 0 — FB_A/FB_B (320x240 CRY16, opaque, X=16, Y=VDB)
;   +32 (16B): Bitmap Object 1 — HUD_FB    (320x240 CRY16, TRANS,  X=16, Y=VDB)
;   +48 (8B):  STOP Object (0, 4)
;   +56 (8B):  Padding (0, 0)
; =============================================================================
InitObjectList:
	lea	OP_TEMPLATE,a0

	; Compute link address of STOP object in OP_LIST_A ($020000 + 48 = $020030)
	; Branch Phrase:
	;   bits 63..43 = 0
	;   bits 42..24 = linkAddr[21..3]  (linkAddr << 21)
	;   bits 23..14 = CC (1 = VC < YPOS, 2 = VC > YPOS) << 14
	;   bits 13..3  = YPOS (half-lines) << 3
	;   bits 2..0   = TYPE = 3
	; In 32-bit big-endian (LongHi, LongLo):
	;   LongHi = linkAddr >> 11  (bits 21..11 of linkAddr -> bits 10..0 of LongHi)
	;   LongLo = ((linkAddr & $7F8) << 21) | (CC << 14) | (YPOS << 3) | 3

	; --- +00: Branch if VC < VDB -> OP_LIST_A + 48 ---
	move.l	#OP_LIST_A+48,d0
	move.l	d0,d1
	lsr.l	#8,d1
	lsr.l	#3,d1			; LongHi = linkAddr >> 11
	move.l	d1,(a0)+

	and.l	#$000007F8,d0
	lsl.l	#8,d0
	lsl.l	#8,d0
	lsl.l	#5,d0			; (linkAddr & $7F8) << 21
	moveq	#0,d2
	move.w	vdb_line,d2
	lsl.l	#3,d2
	or.l	d2,d0
	or.l	#(1<<14)|3,d0		; CC=1 (<), TYPE=3
	move.l	d0,(a0)+

	; --- +08: Branch if VC > VDE -> OP_LIST_A + 48 ---
	move.l	#OP_LIST_A+48,d0
	move.l	d0,d1
	lsr.l	#8,d1
	lsr.l	#3,d1
	move.l	d1,(a0)+

	and.l	#$000007F8,d0
	lsl.l	#8,d0
	lsl.l	#8,d0
	lsl.l	#5,d0
	moveq	#0,d2
	move.w	vde_line,d2
	lsl.l	#3,d2
	or.l	d2,d0
	or.l	#(2<<14)|3,d0		; CC=2 (>), TYPE=3
	move.l	d0,(a0)+

	; --- +16: Bitmap Object 0 — Active Framebuffer (FB_A, opaque, link -> +32) ---
	; Phrase 1:
	;   LongHi = (dataAddr << 8) | (linkAddr >> 11)
	;   LongLo = ((linkAddr & $7F8) << 21) | (HEIGHT << 14) | (YPOS << 3) | 0
	move.l	#FB_A,d0
	lsl.l	#8,d0
	move.l	#OP_LIST_A+32,d1
	move.l	d1,d2
	lsr.l	#8,d2
	lsr.l	#3,d2
	or.l	d2,d0
	move.l	d0,(a0)+

	and.l	#$000007F8,d1
	lsl.l	#8,d1
	lsl.l	#8,d1
	lsl.l	#5,d1
	move.l	#SCR_H,d2
	lsl.l	#8,d2
	lsl.l	#6,d2			; HEIGHT << 14
	or.l	d2,d1
	moveq	#0,d2
	move.w	vdb_line,d2
	lsl.l	#3,d2			; YPOS << 3
	or.l	d2,d1
	move.l	d1,(a0)+

	; Phrase 2 (opaque CRY16, XPOS=14 dead-center, DEPTH=4, PITCH=1, DWIDTH=80, IWIDTH=80, FLAGS=0):
	;   LongHi = $00000005, LongLo = $0140C00E
	move.l	#$00000005,(a0)+
	move.l	#$0140C00E,(a0)+

	; --- +32: Bitmap Object 1 — HUD Overlay (HUD_FB, TRANS, link -> +48) ---
	move.l	#HUD_FB,d0
	lsl.l	#8,d0
	move.l	#OP_LIST_A+48,d1
	move.l	d1,d2
	lsr.l	#8,d2
	lsr.l	#3,d2
	or.l	d2,d0
	move.l	d0,(a0)+

	and.l	#$000007F8,d1
	lsl.l	#8,d1
	lsl.l	#8,d1
	lsl.l	#5,d1
	move.l	#SCR_H,d2
	lsl.l	#8,d2
	lsl.l	#6,d2
	or.l	d2,d1
	moveq	#0,d2
	move.w	vdb_line,d2
	lsl.l	#3,d2
	or.l	d2,d1
	move.l	d1,(a0)+

	; Phrase 2 with TRANS flag (bit 47 -> $00008005), XPOS=14 dead-center
	move.l	#$00008005,(a0)+
	move.l	#$0140C00E,(a0)+

	; --- +48: STOP Object (TYPE = 4) ---
	move.l	#$00000000,(a0)+
	move.l	#$00000004,(a0)+

	; --- +56: Padding ---
	move.l	#$00000000,(a0)+
	move.l	#$00000000,(a0)+

	; Copy template immediately to OP_LIST_A and point OLP to it
	lea	OP_TEMPLATE,a0
	lea	OP_LIST_A,a1
	moveq	#15,d0
.init_cp:
	move.l	(a0)+,(a1)+
	dbra	d0,.init_cp

	move.l	#OP_LIST_A,d0
	swap	d0
	move.l	d0,OLP
	rts

; =============================================================================
; LoadGPU — Copy Tom GPU RISC code into $F03000 SRAM (longword aligned)
; =============================================================================
LoadGPU:
	moveq	#0,d0
	move.l	d0,G_CTRL
	move.l	#$00070007,G_END	; Ensure Tom GPU Big-Endian mode
	lea	GPU_CodeStart,a0
	lea	G_RAM,a1
	move.l	#GPU_CodeEnd,d0
	sub.l	#GPU_CodeStart,d0
	addq.l	#3,d0
	lsr.l	#2,d0
	subq.l	#1,d0
	bmi.s	.done
.loop:
	move.l	(a0)+,(a1)+
	dbra	d0,.loop
.done:
	rts

; =============================================================================
; LoadAndStartDSP — Copy Jerry DSP audio engine into $F1B000 SRAM & launch
; =============================================================================
LoadAndStartDSP:
	moveq	#0,d0
	move.l	d0,D_CTRL		; Halt DSP
	move.l	d0,D_FLAGS		; Force Bank 0, IMASK=0, all DSP interrupts off!
	move.l	#$00070007,D_END	; Ensure Jerry DSP Big-Endian mode
	lea	DSP_CodeStart,a0
	lea	D_RAM,a1
	move.l	#DSP_CodeEnd,d0
	sub.l	#DSP_CodeStart,d0
	addq.l	#3,d0
	lsr.l	#2,d0
	subq.l	#1,d0
	bmi.s	.done
.loop:
	move.l	(a0)+,(a1)+
	dbra	d0,.loop

	; Zero DRAM mailbox (DSP_CMD @ $041040)
	lea	DSP_CMD,a1
	moveq	#15,d0
	moveq	#0,d1
.clr_mb:
	move.l	d1,(a1)+
	dbra	d0,.clr_mb

	; Initialize Jerry I2S DAC (standard Jaguar SCLK=$13, SMODE=$15)
	move.l	#204,DSP_CMD+DCMD_PACE	; Centered for exact 20,774 Hz; fades in after servo locks!
	clr.l	DSP_CMD+DCMD_VOL	; Start muted -> smooth 5s fade-in hides startup lock
	clr.l	dsp_prev_alive
	clr.w	dsp_servo_armed
	move.l	#$13,SCLK
	move.l	#$00000015,SMODE	; INTERNAL | WSEN | FALLING
	move.l	#0,LTXD
	move.l	#0,RTXD

	; Start Jerry DSP at DSP_Entry
	move.l	#DSP_Entry,D_PC
	move.l	#1,D_CTRL		; DSPGO = 1
.done:
	rts

; =============================================================================
; BSS Variables
; =============================================================================
	.bss
	.even
vbl_flag::	ds.w	1
vdb_line::	ds.w	1
vde_line::	ds.w	1
vbl_vi_line::	ds.w	1
frame_counter::	ds.l	1
display_fb::	ds.l	1
render_fb::	ds.l	1
fb3d_disp:	ds.l	1
fb3d_ren:	ds.l	1
last_gpu_3d:	ds.w	1
active_op_buf::	ds.l	1
dsp_prev_alive:	ds.l	1
dsp_target_blks: ds.l	1
dsp_servo_armed: ds.w	1

	.end
