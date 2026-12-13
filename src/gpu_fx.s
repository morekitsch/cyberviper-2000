; =============================================================================
; gpu_fx.s — Tom GPU 32-bit RISC Liquid Lava-Lamp, Shockwave Ripples &
;            Inner-Arena Directional Slipstream (Locked 60 FPS in 4KB SRAM!)
;
; Architecture (zero wall scrolling, bold lava presence, full-screen chaos!):
;   Stage 1A: Full-screen 40x60 organic liquid CRY Lava-Lamp ($22..$72 vivid
;             molten blobs) + Expanding Shockwave Ripple Ring (ripples across
;             the entire lava lamp on every pickup, combo, turbo & crash!)
;   Stage 1B: Inner-Arena-ONLY Directional Liquid Wake (16..303, 34..209) —
;             streams strictly BEHIND snake movement & cools into the lava,
;             so the outer walls NEVER scroll or smear!
;   Stage 2:  Static High-Contrast Black-Framed Beat-Synced Neon Walls
;   Stage 3:  High-Contrast Black-Outlined Rainbow Snake + Pulsing Food & Star
;   Stage 4:  128-Particle Offscreen Cascading Comet-Streak Explosions
;             (blasts right past the walls all the way off all 4 screen edges!)
;   Stage 5:  Signal GCMD_DONE = 1 and halt GPU cleanly
; =============================================================================

	.include "jaguar.inc"
	.include "shared.inc"

	.extern SinTab
	.extern CryRainbow

	.data
	.phrase
GPU_CodeStart::
	.gpu
	.org	G_RAM

; =============================================================================
; GPU_Entry — Invoked once per frame by 68000 (G_PC = GPU_Entry, G_CTRL = 1)
; Global register conventions:
;   r14 = GPU_CMD base ($041000)
;   r15 = src_fb
;   r16 = dst_fb
;   r17 = frame_cnt
;   r18 = game_state
;   r19 = fx_mode (0..3)
;   r20 = fever_timer
;   r21 = beat_pulse
;   r22 = SinTab address
;   r23 = CryRainbow address
; =============================================================================
GPU_Entry::
	movei	#GPU_CMD,r14
	load	(r14),r15
	load	(r14+GCMD_DST_FB/4),r16
	load	(r14+GCMD_FRAME/4),r17
	load	(r14+GCMD_STATE/4),r18
	load	(r14+GCMD_FX_MODE/4),r19
	load	(r14+GCMD_FEVER/4),r20
	load	(r14+GCMD_BEAT/4),r21
	movei	#SinTab,r22
	movei	#CryRainbow,r23

	; Game Over -> full-screen Melt-O-Vision liquid drip!
	moveq	#STATE_MELT_OVER,r0
	cmp	r0,r18
	movei	#Stage1_MeltOVision,r1
	jump	eq,(r1)
	nop

	; =========================================================================
	; STAGE 1A: Full-Screen Bold Liquid Lava-Lamp + Shockwave Ripple (40 x 60)
	; Evaluates 2,400 smooth 8x4 molten cells (~165k cycles -> locked 60 FPS!)
	; Lava intensity stays strictly in $22..$74 (bit 7 = 0), while Shockwave
	; Ring peaks at $C8..$E8 (bit 7 = 1 -> channels into liquid wake too!).
	; =========================================================================
	movei	#GPU_EXT,r24
	load	(r24),r25		; r25 = ripple_r (0 = inactive)
	addq	#4,r24
	load	(r24),r26		; GEXT_RIPPLE_XY
	move	r26,r27
	shrq	#16,r26			; r26 = ripple_cx
	movei	#$FFFF,r0
	and	r0,r27			; r27 = ripple_cy
	addq	#4,r24
	load	(r24),r28		; r28 = ripple_w

	; Lava motion speed: boils 2x faster during Overdrive/Hyper Warp!
	move	r17,r24			; r24 = lava_time
	cmpq	#0,r20
	jr	ne,.boil_fast
	nop
	moveq	#FX_HYPER_WARP,r0
	cmp	r0,r19
	jr	ne,.lava_go
	nop
.boil_fast:
	shlq	#1,r24

.lava_go:
	; Zone-specific lava hue base: (fx_mode * 64) + (lava_time >> 2)
	move	r19,r31
	shlq	#6,r31
	move	r24,r0
	shrq	#2,r0
	add	r0,r31			; r31 = base lava hue

	moveq	#0,r1			; by = 0..59 (each row block = 4 scanlines)
	move	r16,r2			; dst_block_row = dst_fb
	movei	#SCR_STRIDE,r29
	movei	#.la_yloop,r30

.la_yloop:
	; py = by * 4 + 2 (pixel Y center of block)
	move	r1,r11
	shlq	#2,r11
	addq	#2,r11			; r11 = py

	; Precompute vertical lava waves for this 4-line strip:
	; sy1 = SinTab[(by*6 + lava_time) & 255]
	move	r1,r3
	shlq	#2,r3
	add	r1,r3
	add	r1,r3
	add	r24,r3
	movei	#$FF,r0
	and	r0,r3
	shlq	#1,r3
	add	r22,r3
	loadw	(r3),r12		; r12 = sy1 (-127..+127)
	shlq	#16,r12
	sharq	#16,r12

	; sy2 = SinTab[(by*9 - lava_time*2) & 255]
	move	r1,r3
	shlq	#3,r3
	add	r1,r3
	move	r24,r4
	shlq	#1,r4
	sub	r4,r3
	and	r0,r3
	shlq	#1,r3
	add	r22,r3
	loadw	(r3),r13		; r13 = sy2 (-127..+127)
	shlq	#16,r13
	sharq	#16,r13

	; |py - ripple_cy| precomputed once per row in r4!
	move	r11,r4
	sub	r27,r4
	abs	r4			; r4 = abs(py - rcy)

	move	r2,r5			; dst_ptr for col 0
	moveq	#0,r3			; bx = 0..39 (each col = 8 pixels = 16 bytes)

.la_xloop:
	; 1. Evaluate bold organic lava-lamp blob height:
	;    idx = (bx*7 + (sy1 >> 1) + lava_time) & 255
	move	r3,r6
	shlq	#3,r6
	sub	r3,r6			; bx * 7
	move	r12,r7
	sharq	#1,r7
	add	r7,r6
	add	r24,r6
	movei	#$FF,r0
	and	r0,r6
	shlq	#1,r6
	add	r22,r6
	loadw	(r6),r7
	shlq	#16,r7
	sharq	#16,r7
	add	r13,r7			; r7 = lava height h (-254..+254)

	; 2. Compute vibrant molten CRY color (Y in $22..$72 — bold, lush, distinct blobs!)
	move	r7,r6
	sharq	#2,r6
	add	r31,r6			; Chroma index
	and	r0,r6
	add	r23,r6
	loadb	(r6),r8			; r8 = CRY chroma byte

	; Shape molten blob curve: troughs=$22..$34, bright rounded lava blobs=$48..$72!
	movei	#256,r0
	add	r0,r7			; 0..510
	shrq	#3,r7			; 0..63
	movei	#34,r0			; Base $22 trough
	cmpq	#15,r7
	jr	mi,.la_trough
	nop
	; Inside molten lava blob! Boost into rich $44..$72 luminance + kick pulse!
	addq	#14,r7
	move	r21,r9
	shrq	#4,r9			; +0..15 beat throb inside glowing lava blobs!
	add	r9,r7
	movei	#$72,r9			; Cap strictly below $78 so bit 7 stays 0!
	cmp	r9,r7
	jr	mi,.la_yok
	nop
	move	r9,r7
	jr	.la_yok
	nop
.la_trough:
	add	r0,r7			; $22..$31 velvety liquid fluid
.la_yok:
	; 3. Shockwave Ripple Chaos Overlay (if ripple_r > 0)!
	cmpq	#0,r25
	movei	#.la_pack,r0
	jump	eq,(r0)
	nop
	; px = bx * 8 + 4; dist = abs(px - rcx) + abs(py - rcy)
	move	r3,r6
	shlq	#3,r6
	addq	#4,r6
	sub	r26,r6
	abs	r6
	add	r4,r6			; r6 = Manhattan radius from pickup/explosion!
	sub	r25,r6
	abs	r6			; r6 = |dist - ripple_r|
	cmp	r28,r6			; inside shockwave band?
	jr	pl,.la_pack
	nop
	; RIPPLE HIT! Twist hue dramatically & blaze intensity up to $D4!
	movei	#$60,r0
	add	r0,r8
	movei	#$FF,r0
	and	r0,r8
	add	r23,r8
	loadb	(r8),r8
	movei	#$D4,r7			; Blazing shockwave wave crest!

.la_pack:
	shlq	#8,r8
	or	r7,r8			; CRY16 pixel
	move	r8,r9
	shlq	#16,r9
	or	r8,r9			; r9 = [lava, lava] packed 2-pixel long

	; Fill 8x4 pixel block (4 rows x 4 longs = 16 fast 32-bit stores!)
	move	r5,r6
	moveq	#4,r10
.la_fill4:
	store	r9,(r6)
	addq	#4,r6
	store	r9,(r6)
	addq	#4,r6
	store	r9,(r6)
	addq	#4,r6
	store	r9,(r6)
	subq	#12,r6
	add	r29,r6
	subq	#1,r10
	jr	ne,.la_fill4
	nop

	addq	#16,r5			; Next 8px column
	addq	#1,r3
	movei	#40,r0
	cmp	r0,r3
	movei	#.la_xloop,r0
	jump	ne,(r0)
	nop

	; Advance dst_block_row by 4 scanlines (2560 bytes)
	movei	#(4*SCR_STRIDE),r0
	add	r0,r2
	addq	#1,r1
	movei	#60,r0
	cmp	r0,r1
	jump	ne,(r30)
	nop

	; =========================================================================
	; STAGE 1B: Inner-Arena-ONLY Directional Liquid Wake (16..303, 34..209)
	; Carves a glowing molten slipstream strictly BEHIND the snake's heading
	; and NEVER touches or scrolls the static outer walls!
	; =========================================================================
	load	(r14+GCMD_SNAKE_DIR/4),r1
	moveq	#0,r26			; dx_bytes (-4, 0, +4)
	moveq	#0,r27			; dy_lines (-2, 0, +2)
	cmpq	#DIR_UP,r1
	jr	ne,.w_rt
	nop
	moveq	#2,r27
	neg	r27			; Snake UP -> wake cascades DOWN
	jr	.w_dir_ok
	nop
.w_rt:	cmpq	#DIR_RIGHT,r1
	jr	ne,.w_dn
	nop
	moveq	#4,r26			; Snake RIGHT -> wake streams LEFT
	jr	.w_dir_ok
	nop
.w_dn:	cmpq	#DIR_DOWN,r1
	jr	ne,.w_lt
	nop
	moveq	#2,r27			; Snake DOWN -> wake streams UP
	jr	.w_dir_ok
	nop
.w_lt:	moveq	#4,r26
	neg	r26			; Snake LEFT -> wake streams RIGHT

.w_dir_ok:
	; Select wake decay: 15/16 long liquid channel in Overdrive/Hyper Warp, 7/8 normally
	movei	#$00F800F8,r24
	moveq	#3,r25
	cmpq	#0,r20
	jr	ne,.w_long
	nop
	moveq	#FX_HYPER_WARP,r0
	cmp	r0,r19
	jr	ne,.w_start
	nop
.w_long:
	movei	#$00F000F0,r24
	moveq	#4,r25

.w_start:
	; Loop strictly over inner arena scanlines: y = ARENA_Y .. ARENA_Y+ARENA_H-1 (34..209)
	movei	#ARENA_Y,r1
	movei	#(ARENA_Y+ARENA_H),r28
	movei	#(((ARENA_Y)*SCR_STRIDE)+(ARENA_X*2)),r2
	add	r16,r2			; dst_row = dst_fb + ARENA_Y*640 + ARENA_X*2
	movei	#.wk_yloop,r30
	movei	#$00800080,r31		; Bit 7 mask: Y >= $80 = active glowing wake/particle!
	movei	#$000000FF,r12		; Constant byte mask for $FE pickup check
	movei	#$000000FE,r13		; Stationary Food / Overdrive intensity tag ($FE)

.wk_yloop:
	; Clamp src_y strictly inside [ARENA_Y .. ARENA_Y+ARENA_H-1] -> NEVER samples walls!
	move	r1,r3
	add	r27,r3
	movei	#ARENA_Y,r0
	cmp	r0,r3
	jr	pl,.wy_hi
	nop
	move	r0,r3
.wy_hi:	cmp	r28,r3
	jr	mi,.wy_ok
	nop
	move	r28,r3
	subq	#1,r3
.wy_ok:
	; Compute src_row inside arena (clamping horizontal drift inside arena width!)
	mult	r29,r3
	movei	#(ARENA_X*2),r0
	add	r0,r3
	add	r15,r3			; r3 = src_fb + src_y*640 + ARENA_X*2

	; Add liquid sine curl in CYBER SHEAR mode (+/- 2px gentle liquid wobble)
	move	r26,r4			; r4 = effective dx_bytes
	moveq	#FX_CYBER_SHEAR,r0
	cmp	r0,r19
	jr	ne,.wx_go
	nop
	move	r1,r5
	shlq	#2,r5
	add	r17,r5
	and	r12,r5
	shlq	#1,r5
	add	r22,r5
	loadw	(r5),r6
	shlq	#16,r6
	sharq	#22,r6			; -1..0..+1 longs
	shlq	#2,r6
	add	r6,r4
.wx_go:
	; Trim 4px inner margin on left/right so walls NEVER bleed in!
	move	r2,r5			; dst_ptr
	movei	#140,r6			; 140 longs = 280 inner px
	addq	#8,r3
	addq	#8,r5
	add	r4,r3			; apply directional slipstream dx!
	movei	#.wk_xloop,r11

.wk_xloop:
	load	(r3),r7
	addq	#4,r3
	move	r7,r8
	and	r31,r8			; Fast skip (~96% of arena): neither pixel >= $80 -> keep lava!
	cmpq	#0,r8
	movei	#.wk_skip,r0
	jump	eq,(r0)
	nop
	; Exclude stationary Food & Overdrive Orb pixels (tagged with Y == $FE)!
	; Check right pixel low byte (bits 7..0) and left pixel low byte (bits 23..16)
	move	r7,r8
	and	r12,r8
	cmp	r13,r8
	jump	eq,(r0)			; Right pixel is stationary pickup -> do not trail!
	nop
	move	r7,r8
	shrq	#16,r8
	and	r12,r8
	cmp	r13,r8
	jump	eq,(r0)			; Left pixel is stationary pickup -> do not trail!
	nop
	; Cool glowing liquid snake/particle wake (7/8 or 15/16) & write if still >= $80!
	move	r7,r9
	and	r24,r9
	sh	r25,r9
	sub	r9,r7
	move	r7,r8
	and	r31,r8
	cmpq	#0,r8
	jr	eq,.wk_skip
	nop
	store	r7,(r5)
.wk_skip:
	addq	#4,r5
	subq	#1,r6
	jump	ne,(r11)
	nop

	add	r29,r2
	addq	#1,r1
	cmp	r28,r1
	jump	ne,(r30)
	nop

	movei	#Stage2_Grid,r0
	jump	(r0)
	nop

; =============================================================================
; Stage1_MeltOVision — Tempest 2000 Liquid Neon Screen Drip (STATE_MELT_OVER)
; =============================================================================
Stage1_MeltOVision:
	moveq	#0,r1
	move	r16,r2
	movei	#$00F000F0,r24
	movei	#SCR_H,r28
	movei	#SCR_STRIDE,r29
	movei	#.ml_yloop,r30
	movei	#$FF,r31
	movei	#.ml_strip,r27

.ml_yloop:
	moveq	#0,r3
	move	r2,r5
	movei	#40,r26
.ml_strip:
	move	r3,r4
	shlq	#3,r4
	add	r3,r4
	add	r3,r4
	add	r3,r4
	add	r17,r4
	and	r31,r4
	shlq	#1,r4
	add	r22,r4
	loadw	(r4),r6
	shlq	#16,r6
	sharq	#16,r6
	movei	#128,r0
	add	r0,r6
	shrq	#6,r6
	addq	#1,r6

	move	r1,r7
	sub	r6,r7
	cmpq	#0,r7
	jr	pl,.ml_syok
	nop
	moveq	#0,r7
.ml_syok:
	mult	r29,r7
	add	r15,r7
	move	r3,r8
	shlq	#4,r8
	add	r8,r7

	moveq	#4,r8
.ml_4:
	load	(r7),r9
	addq	#4,r7
	move	r9,r11
	and	r24,r11
	shrq	#4,r11
	sub	r11,r9
	store	r9,(r5)
	addq	#4,r5
	subq	#1,r8
	jr	ne,.ml_4
	nop

	addq	#1,r3
	cmp	r26,r3
	jump	ne,(r27)
	nop

	add	r29,r2
	addq	#1,r1
	cmp	r28,r1
	jump	ne,(r30)
	nop

	movei	#Stage4_Particles,r0
	jump	(r0)
	nop

; =============================================================================
; STAGE 2: Static High-Contrast Black-Framed Beat-Synced Neon Playfield Border
; =============================================================================
Stage2_Grid:
	move	r17,r1
	shlq	#1,r1
	movei	#$FF,r0
	and	r0,r1
	add	r23,r1
	loadb	(r1),r2
	shlq	#8,r2
	movei	#$A0,r3
	add	r21,r3
	sat8	r3
	or	r3,r2
	move	r2,r3
	shlq	#16,r3
	or	r2,r3			; r3 = [border, border]
	moveq	#0,r8			; r8 = [black, black]

	; Top & bottom static neon borders with crisp black contrast framing
	movei	#(((ARENA_Y-2)*SCR_STRIDE)+((ARENA_X-2)*2)),r4
	add	r16,r4
	movei	#(((ARENA_Y+ARENA_H)*SCR_STRIDE)+((ARENA_X-2)*2)),r5
	add	r16,r5
	movei	#146,r6
	movei	#SCR_STRIDE,r7
	movei	#.hbar,r11
.hbar:
	sub	r7,r4
	store	r8,(r4)
	add	r7,r4
	store	r3,(r4)
	add	r7,r4
	store	r3,(r4)
	sub	r7,r4

	store	r3,(r5)
	add	r7,r5
	store	r3,(r5)
	add	r7,r5
	store	r8,(r5)
	sub	r7,r5
	sub	r7,r5

	addq	#4,r4
	addq	#4,r5
	subq	#1,r6
	jump	ne,(r11)
	nop

	; Left & right static neon borders with black outer frame
	movei	#(((ARENA_Y-2)*SCR_STRIDE)+((ARENA_X-4)*2)),r4
	add	r16,r4
	movei	#(((ARENA_Y-2)*SCR_STRIDE)+((ARENA_X+ARENA_W)*2)),r5
	add	r16,r5
	movei	#(ARENA_H+4),r6
.vbar:
	store	r8,(r4)
	addq	#4,r4
	store	r3,(r4)
	subq	#4,r4
	store	r3,(r5)
	addq	#4,r5
	store	r8,(r5)
	subq	#4,r5
	add	r7,r4
	add	r7,r5
	subq	#1,r6
	jr	ne,.vbar
	nop

; =============================================================================
; STAGE 3: High-Contrast Black-Outlined Rainbow Snake + Pulsing Food & Star
; =============================================================================
Stage3_Snake:
	movei	#SCR_STRIDE,r7
	moveq	#0,r27			; r27 = CRY_BLACK ($0000)

	; --- Draw Food (pulsing neon diamond with jet-black contrast halo!) ---
	load	(r14+GCMD_FOOD_XY/4),r1
	move	r1,r2
	shrq	#16,r1
	movei	#$FFFF,r0
	and	r0,r2
	shlq	#3,r2
	movei	#ARENA_Y,r0
	add	r0,r2
	mult	r7,r2
	shlq	#3,r1
	movei	#ARENA_X,r0
	add	r0,r1
	shlq	#1,r1
	add	r1,r2
	add	r16,r2

	move	r17,r3
	shlq	#2,r3
	movei	#$FF,r0
	and	r0,r3
	add	r23,r3
	loadb	(r3),r4
	shlq	#8,r4
	movei	#$FE,r0			; $FE tag: visually identical to $FF, never trails!
	or	r0,r4
	move	r4,r8
	shlq	#16,r8
	or	r4,r8
	movei	#$88FE,r5		; White-hot core ($88FE)
	move	r5,r9
	shlq	#16,r9
	or	r5,r9

	; Row 0: black cap
	move	r2,r3
	addq	#4,r3
	store	r27,(r3)
	addq	#4,r3
	store	r27,(r3)
	; Row 1
	add	r7,r2
	move	r2,r3
	addq	#2,r3
	storew	r27,(r3)
	addq	#2,r3
	storew	r27,(r3)
	addq	#2,r3
	storew	r4,(r3)
	addq	#2,r3
	storew	r4,(r3)
	addq	#2,r3
	storew	r27,(r3)
	addq	#2,r3
	storew	r27,(r3)
	; Row 2
	add	r7,r2
	move	r2,r3
	store	r27,(r3)
	addq	#4,r3
	storew	r4,(r3)
	addq	#2,r3
	storew	r5,(r3)
	addq	#2,r3
	storew	r5,(r3)
	addq	#2,r3
	storew	r4,(r3)
	addq	#2,r3
	store	r27,(r3)
	; Row 3
	add	r7,r2
	move	r2,r3
	storew	r27,(r3)
	addq	#2,r3
	storew	r4,(r3)
	addq	#2,r3
	store	r9,(r3)
	addq	#4,r3
	store	r9,(r3)
	addq	#4,r3
	storew	r4,(r3)
	addq	#2,r3
	storew	r27,(r3)
	; Row 4
	add	r7,r2
	move	r2,r3
	storew	r27,(r3)
	addq	#2,r3
	storew	r4,(r3)
	addq	#2,r3
	store	r9,(r3)
	addq	#4,r3
	store	r9,(r3)
	addq	#4,r3
	storew	r4,(r3)
	addq	#2,r3
	storew	r27,(r3)
	; Row 5
	add	r7,r2
	move	r2,r3
	store	r27,(r3)
	addq	#4,r3
	storew	r4,(r3)
	addq	#2,r3
	storew	r5,(r3)
	addq	#2,r3
	storew	r5,(r3)
	addq	#2,r3
	storew	r4,(r3)
	addq	#2,r3
	store	r27,(r3)
	; Row 6
	add	r7,r2
	move	r2,r3
	addq	#2,r3
	storew	r27,(r3)
	addq	#2,r3
	storew	r27,(r3)
	addq	#2,r3
	storew	r4,(r3)
	addq	#2,r3
	storew	r4,(r3)
	addq	#2,r3
	storew	r27,(r3)
	addq	#2,r3
	storew	r27,(r3)
	; Row 7: black bottom cap + subtle symmetric pulsing corner glints!
	add	r7,r2
	move	r2,r3
	addq	#4,r3
	store	r27,(r3)
	addq	#4,r3
	store	r27,(r3)
	btst	#3,r17
	jr	eq,.chk_bonus_draw
	nop
	; Symmetric corner sparkles (top-left, top-right, bottom-left, bottom-right)
	storew	r4,(r2)
	move	r2,r3
	addq	#14,r3
	storew	r4,(r3)
	movei	#(7*SCR_STRIDE),r0
	sub	r0,r2
	storew	r4,(r2)
	move	r2,r3
	addq	#14,r3
	storew	r4,(r3)

	; --- Draw Overdrive Bonus Orb (if bonus_x >= 0) ---
.chk_bonus_draw:
	load	(r14+GCMD_BONUS_XY/4),r1
	cmpq	#0,r1
	movei	#.draw_snake,r0
	jump	mi,(r0)
	nop
	move	r1,r2
	shrq	#16,r1
	movei	#$FFFF,r0
	and	r0,r2
	shlq	#3,r2
	movei	#ARENA_Y,r0
	add	r0,r2
	mult	r7,r2
	shlq	#3,r1
	movei	#ARENA_X,r0
	add	r0,r1
	shlq	#1,r1
	add	r1,r2
	add	r16,r2

	movei	#$FFFE,r4		; Solar Yellow ($FFFE tag: never trails!)
	btst	#2,r17
	jr	eq,.b_col
	nop
	movei	#$08FE,r4		; Electric Cyan ($08FE tag: never trails!)
.b_col:
	move	r4,r8
	shlq	#16,r8
	or	r4,r8

	move	r2,r3
	moveq	#8,r6
.b_bg:
	store	r27,(r3)
	addq	#4,r3
	store	r27,(r3)
	addq	#4,r3
	store	r27,(r3)
	addq	#4,r3
	store	r27,(r3)
	subq	#12,r3
	add	r7,r3
	subq	#1,r6
	jr	ne,.b_bg
	nop

	move	r2,r3
	addq	#6,r3
	moveq	#8,r6
.b_vert:
	storew	r4,(r3)
	addq	#2,r3
	storew	r4,(r3)
	subq	#2,r3
	add	r7,r3
	subq	#1,r6
	jr	ne,.b_vert
	nop
	move	r2,r3
	add	r7,r3
	add	r7,r3
	add	r7,r3
	store	r8,(r3)
	addq	#4,r3
	store	r9,(r3)
	addq	#4,r3
	store	r9,(r3)
	addq	#4,r3
	store	r8,(r3)
	subq	#12,r3
	add	r7,r3
	store	r8,(r3)
	addq	#4,r3
	store	r9,(r3)
	addq	#4,r3
	store	r9,(r3)
	addq	#4,r3
	store	r8,(r3)

	; --- Draw High-Contrast Black-Outlined Rainbow Snake (tail -> head) ---
.draw_snake:
	load	(r14+GCMD_SNAKE_LEN/4),r1
	cmpq	#0,r1
	movei	#Stage4_Particles,r0
	jump	eq,(r0)
	nop

	load	(r14+GCMD_SNAKE_HEAD/4),r2
	sub	r1,r2
	addq	#1,r2
	movei	#SNAKE_MASK,r24
	and	r24,r2
	movei	#SNAKE_RING,r25
	moveq	#0,r26
	movei	#.sn_loop,r30

.sn_loop:
	move	r2,r3
	shlq	#1,r3
	add	r25,r3
	loadb	(r3),r4
	addq	#1,r3
	loadb	(r3),r5

	shlq	#3,r5
	movei	#ARENA_Y,r0
	add	r0,r5
	mult	r7,r5
	shlq	#3,r4
	movei	#ARENA_X,r0
	add	r0,r4
	shlq	#1,r4
	add	r4,r5
	add	r16,r5

	move	r26,r6
	shlq	#3,r6
	move	r17,r8
	shlq	#2,r8
	add	r8,r6
	movei	#$FF,r0
	and	r0,r6
	add	r23,r6
	loadb	(r6),r8
	shlq	#8,r8
	movei	#$FF,r0
	or	r0,r8
	move	r8,r10
	shlq	#16,r10
	or	r8,r10
	movei	#CRY_WHITE,r12

	; Row 0: black top outline
	move	r5,r3
	store	r27,(r3)
	addq	#4,r3
	store	r27,(r3)
	addq	#4,r3
	store	r27,(r3)
	addq	#4,r3
	store	r27,(r3)

	; Rows 1..6: [B N N N N N N B]
	moveq	#6,r11
	add	r7,r5
.sn_rows:
	move	r5,r3
	storew	r27,(r3)
	addq	#2,r3
	storew	r8,(r3)
	addq	#2,r3
	store	r10,(r3)
	addq	#4,r3
	store	r10,(r3)
	addq	#4,r3
	storew	r8,(r3)
	addq	#2,r3
	storew	r27,(r3)
	add	r7,r5
	subq	#1,r11
	jr	ne,.sn_rows
	nop

	; Row 7: black bottom outline
	move	r5,r3
	store	r27,(r3)
	addq	#4,r3
	store	r27,(r3)
	addq	#4,r3
	store	r27,(r3)
	addq	#4,r3
	store	r27,(r3)

	movei	#(4*SCR_STRIDE),r0
	sub	r0,r5
	addq	#1,r26
	cmp	r1,r26
	movei	#.sn_head,r0
	jump	eq,(r0)
	nop

	; Body specular highlight
	move	r5,r3
	addq	#6,r3
	storew	r12,(r3)
	addq	#2,r3
	storew	r12,(r3)
	add	r7,r5
	move	r5,r3
	addq	#6,r3
	storew	r12,(r3)
	addq	#2,r3
	storew	r12,(r3)
	movei	#.sn_next,r0
	jump	(r0)
	nop

.sn_head:
	sub	r7,r5
	move	r5,r3
	addq	#4,r3
	storew	r12,(r3)
	addq	#6,r3
	storew	r12,(r3)
	add	r7,r5
	move	r5,r3
	addq	#4,r3
	storew	r12,(r3)
	addq	#6,r3
	storew	r12,(r3)
	add	r7,r5
	move	r5,r3
	addq	#4,r3
	storew	r27,(r3)
	addq	#6,r3
	storew	r27,(r3)

.sn_next:
	addq	#1,r2
	and	r24,r2
	cmp	r1,r26
	jump	ne,(r30)
	nop

; =============================================================================
; STAGE 4: 128-Particle Offscreen Cascading Comet-Streak Explosions!
; High velocity (2.5..7.5 px/frame), long life (48..95 frames) + comet tails —
; blasts right past the static walls and cascades all the way offscreen!
; =============================================================================
Stage4_Particles:
	movei	#PARTICLE_POOL,r24
	movei	#SCR_STRIDE,r7

	load	(r14+GCMD_SPAWN_REQ/4),r1
	cmpq	#0,r1
	movei	#.update_parts,r0
	jump	eq,(r0)
	nop

	moveq	#0,r0
	store	r0,(r14+GCMD_SPAWN_REQ/4)

	load	(r14+GCMD_SPAWN_XY/4),r2
	move	r2,r3
	shrq	#16,r2
	movei	#$FFFF,r0
	and	r0,r3
	shlq	#16,r2
	shlq	#16,r3
	load	(r14+GCMD_SPAWN_COL/4),r4

	move	r24,r5
	movei	#PART_COUNT,r6
	move	r17,r8
	shlq	#3,r8
	movei	#.sp_loop,r30
	movei	#$FF,r31
	movei	#SinTab+128,r27

.sp_loop:
	move	r5,r0
	addq	#12,r0
	load	(r0),r9
	shrq	#16,r9
	cmpq	#0,r9
	jr	eq,.sp_fill
	nop
	movei	#64,r0
	cmp	r0,r1
	movei	#.sp_skip,r0
	jump	mi,(r0)
	nop

.sp_fill:
	move	r8,r9
	and	r31,r9
	shlq	#1,r9
	move	r27,r10
	add	r9,r10
	loadw	(r10),r11		; cos (-127..+127)
	shlq	#16,r11
	sharq	#16,r11
	move	r22,r10
	add	r9,r10
	loadw	(r10),r12		; sin (-127..+127)
	shlq	#16,r12
	sharq	#16,r12

	; Fast high-energy velocities (2.5..7.5 px/frame -> cascades all the way offscreen!)
	move	r8,r10
	moveq	#3,r0
	and	r0,r10
	addq	#2,r10			; 2..5
	moveq	#3,r0
	imult	r0,r10			; 6, 9, 12, 15 -> 3.0..7.5 px/frame!
	imult	r10,r11
	imult	r10,r12

	shlq	#16,r11
	movei	#$FFFF,r0
	and	r0,r12
	or	r12,r11

	; Long life (48..79 frames -> travels 200..400+ px off all 4 edges!)
	move	r8,r12
	moveq	#31,r0
	and	r0,r12
	movei	#48,r0
	add	r0,r12
	shlq	#16,r12
	move	r4,r10
	add	r8,r10
	and	r31,r10
	add	r23,r10
	loadb	(r10),r10
	shlq	#8,r10
	or	r10,r12
	or	r31,r12

	move	r5,r0
	store	r2,(r0)
	addq	#4,r0
	store	r3,(r0)
	addq	#4,r0
	store	r11,(r0)
	addq	#4,r0
	store	r12,(r0)

	addq	#13,r8
	subq	#1,r1
	jr	eq,.update_parts
	nop

.sp_skip:
	addq	#16,r5
	addq	#7,r8
	subq	#1,r6
	jump	ne,(r30)
	nop

	; --- Update & Plot All Active Particles as Blazing 2x2 Comet Streaks! ---
.update_parts:
	move	r24,r5
	movei	#PART_COUNT,r6
	movei	#.up_loop,r30
	movei	#314,r28
	movei	#234,r29
	movei	#.up_next,r27

.up_loop:
	move	r5,r0
	addq	#12,r0
	load	(r0),r9
	move	r9,r10
	shrq	#16,r10
	cmpq	#0,r10
	jump	eq,(r27)
	nop

	subq	#1,r10
	move	r10,r11
	shlq	#16,r11
	movei	#$FFFF,r0
	and	r0,r9
	or	r9,r11
	move	r5,r0
	addq	#12,r0
	store	r11,(r0)

	; Integrate position: x += vx, y += vy (keep prev_x, prev_y for comet streak!)
	move	r5,r0
	load	(r0),r1			; old x
	addq	#4,r0
	load	(r0),r2			; old y
	addq	#4,r0
	load	(r0),r3			; vx | vy
	move	r1,r12			; save prev x
	move	r2,r13			; save prev y
	move	r3,r4
	sharq	#16,r3
	shlq	#8,r3
	shlq	#16,r4
	sharq	#16,r4
	shlq	#8,r4
	add	r3,r1
	add	r4,r2
	move	r5,r0
	store	r1,(r0)
	addq	#4,r0
	store	r2,(r0)

	; Clip head to full screen [4..314, 4..234] -> blasts right past walls all the way offscreen!
	sharq	#16,r1
	sharq	#16,r2
	movei	#.up_kill,r0
	cmpq	#4,r1
	jump	mi,(r0)
	nop
	cmp	r28,r1
	jump	pl,(r0)
	nop
	cmpq	#4,r2
	jump	mi,(r0)
	nop
	cmp	r29,r2
	jump	pl,(r0)
	nop

	; Plot white-hot 2x2 comet head
	mult	r7,r2
	shlq	#1,r1
	add	r1,r2
	add	r16,r2
	movei	#CRY_WHITE,r10
	storew	r10,(r2)
	addq	#2,r2
	storew	r10,(r2)
	subq	#2,r2
	add	r7,r2
	storew	r10,(r2)
	addq	#2,r2
	storew	r10,(r2)

	; Plot vibrant neon 2x2 comet tail at previous position (prev_x, prev_y)
	sharq	#16,r12
	sharq	#16,r13
	cmpq	#4,r12
	jump	mi,(r27)
	nop
	cmp	r28,r12
	jump	pl,(r27)
	nop
	cmpq	#4,r13
	jump	mi,(r27)
	nop
	cmp	r29,r13
	jump	pl,(r27)
	nop
	mult	r7,r13
	shlq	#1,r12
	add	r12,r13
	add	r16,r13
	storew	r9,(r13)
	addq	#2,r13
	storew	r9,(r13)
	subq	#2,r13
	add	r7,r13
	storew	r9,(r13)
	addq	#2,r13
	storew	r9,(r13)
	jump	(r27)
	nop

.up_kill:
	moveq	#0,r0
	move	r5,r1
	addq	#12,r1
	store	r0,(r1)

.up_next:
	addq	#16,r5
	subq	#1,r6
	jump	ne,(r30)
	nop

; =============================================================================
; STAGE 5: Signal Frame Complete & Halt Tom GPU Cleanly
; =============================================================================
	moveq	#1,r0
	store	r0,(r14+GCMD_DONE/4)
	moveq	#0,r0
	movei	#G_CTRL,r1
	store	r0,(r1)
	nop
	nop

GPU_RamEnd::
	.68000
	.data
	.phrase
GPU_CodeEnd::
	.end
