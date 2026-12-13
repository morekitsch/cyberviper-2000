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
	; Load 90s Cyber-AI Face morph map pointer (r18) & weight 0..255 (r11)
	movei	#(GPU_EXT+GEXT_FACE_PTR),r0
	load	(r0),r18
	addq	#4,r0
	load	(r0),r11		; r11 = face_amt (0..255)

.la_yloop:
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

	; |py - ripple_cy| precomputed once per row in r4! (py = by * 4 + 2)
	move	r1,r4
	shlq	#2,r4
	addq	#2,r4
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
	; 2B. Subtle 90s Cyber-AI Face Morphing Out of Live Lava Palette (r11 = 0..166)!
	cmpq	#0,r11
	movei	#.la_rip,r0
	jump	eq,(r0)			; Silent -> zero cost, pure molten lava!
	nop
	loadb	(r18),r6		; r6 = FaceMap[by*40 + bx]
	addq	#1,r18			; Advance face map pointer
	cmpq	#0,r6
	jump	eq,(r0)			; Outside oval silhouette -> keep pure lava!
	nop
	move	r6,r9
	movei	#$7F,r0
	and	r0,r9			; r9 = target overexposed face Y ($06..$76)
	sub	r7,r9			; signed (y_face - y_lava)
	imult	r11,r9			; ~65% real alpha morph with live molten lava!
	sharq	#8,r9
	add	r9,r7			; r7 = subtly sculpted liquid lava luminance!
	; Once face emerges (face_amt >= 72), tint into 90s overexposed white/cyan AI hologram
	; while keeping the 65% alpha lava luminance blend rippling through her!
	movei	#72,r0
	cmp	r0,r11
	movei	#.la_rip,r9
	jump	mi,(r9)
	nop
	movei	#$28,r8			; Cool 90s hologram cyan-silver rim & midtones
	btst	#7,r6			; Bit 7 = sculpted talking lips?
	jr	eq,.la_fhi
	nop
	movei	#$B0,r8			; Vivid electric cyber-magenta talking lips!
	jr	.la_rip
	nop
.la_fhi:
	movei	#$52,r0			; Overexposed high-key face highlight threshold (at 65% alpha)
	cmp	r0,r7
	jr	mi,.la_rip
	nop
	movei	#$88,r8			; Blazing overexposed CRT white-silver!

.la_rip:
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
	movei	#.wk_skip,r10		; Preload skip target outside 24,640-iter loop!

.wk_xloop:
	load	(r3),r7
	addq	#4,r3
	move	r7,r8
	and	r31,r8			; Fast skip (~96% of arena): neither pixel >= $80 -> keep lava!
	cmpq	#0,r8
	jump	eq,(r10)
	nop
	; Exclude stationary Food & Overdrive Orb pixels (tagged with Y == $FE)!
	; Check right pixel low byte (bits 7..0) and left pixel low byte (bits 23..16)
	move	r7,r8
	and	r12,r8
	cmp	r13,r8
	jump	eq,(r10)		; Right pixel is stationary pickup -> do not trail!
	nop
	move	r7,r8
	shrq	#16,r8
	and	r12,r8
	cmp	r13,r8
	jump	eq,(r10)		; Left pixel is stationary pickup -> do not trail!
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
; STAGE 4.5: 3D Overdrive Perspective Plane Pivot (Tom GPU + 64-bit Blitter!)
; Projects live 320x240 2D arena (r16) onto a 3-axis pivoting 3D monolith slab
; floating in starry hyperspace (FB_3D_A / FB_3D_B). Zero cost when flat 2D!
; =============================================================================
Stage45_3DPlane:
	movei	#GPU_3D,r24
	load	(r24),r0		; G3D_ACTIVE
	cmpq	#0,r0
	movei	#Stage5_Done,r1
	jump	eq,(r1)
	nop

	; Ensure standard unsigned integer divide mode (G_DIVCTRL = 0)
	moveq	#0,r0
	movei	#G_DIVCTRL,r1
	store	r0,(r1)

	; Load output 3D framebuffer into r25 (preserved throughout Stage 4.5)
	move	r24,r0
	addq	#G3D_OUT_FB,r0
	load	(r0),r25		; r25 = FB_3D_A or FB_3D_B
	movei	#B_CMD,r29		; r29 = Blitter command/status ($F02238)

	; --- Draw crisp 2px holographic cyan-white rim around outer edge of 2D card ---
	movei	#$08FF08FF,r2		; Blazing electric cyan slab rim
	movei	#SCR_STRIDE,r7
	move	r16,r3
	add	r7,r3			; y = 1
	movei	#(237*SCR_STRIDE),r4
	add	r16,r4			; y = 237
	movei	#160,r5			; 160 longs = 320 px
.rim_h:
	store	r2,(r3)
	add	r7,r3
	store	r2,(r3)
	sub	r7,r3
	addq	#4,r3
	store	r2,(r4)
	add	r7,r4
	store	r2,(r4)
	sub	r7,r4
	addq	#4,r4
	subq	#1,r5
	jr	ne,.rim_h
	nop

	move	r16,r3
	addq	#2,r3			; x = 1..2
	movei	#(317*2),r4
	add	r16,r4			; x = 317..318
	movei	#SCR_H,r5
.rim_v:
	storew	r2,(r3)
	addq	#2,r3
	storew	r2,(r3)
	subq	#2,r3
	add	r7,r3
	storew	r2,(r4)
	addq	#2,r4
	storew	r2,(r4)
	subq	#2,r4
	add	r7,r4
	subq	#1,r5
	jr	ne,.rim_v
	nop

	; --- 4.5A: Kick 64-bit Phrase-Mode Blitter Clear of FB_3D to pitch black ---
.wait_b0:
	nop
	nop
	nop
	load	(r29),r0
	btst	#0,r0
	jr	eq,.wait_b0
	nop

	movei	#A1_BASE,r1
	store	r25,(r1)		; A1_BASE = FB_3D
	movei	#$00004220,r0		; PITCH1 | PIXEL16 | WID320 | XADDPHR
	movei	#A1_FLAGS,r1
	store	r0,(r1)
	moveq	#0,r0
	movei	#A1_PIXEL,r1
	store	r0,(r1)
	movei	#A1_FPIXEL,r1
	store	r0,(r1)
	movei	#$0001FEC0,r0		; Y += 1, X -= 320
	movei	#A1_STEP,r1
	store	r0,(r1)
	moveq	#0,r0
	movei	#A1_FSTEP,r1
	store	r0,(r1)
	movei	#B_PATD,r1
	store	r0,(r1)
	addq	#4,r1
	store	r0,(r1)
	movei	#$00F00140,r0		; 240 lines x 320 pixels
	movei	#B_COUNT,r1
	store	r0,(r1)
	movei	#$00010200,r0		; PATDSEL | UPDA1 (runs in parallel with GPU!)
	store	r0,(r29)

	; --- 4.5B: Initialize SCAN_TABLE (240 rows) while Blitter clears FB_3D! ---
	movei	#SCAN_TABLE,r28
	move	r28,r1
	movei	#SCR_H,r2
	movei	#$00007FFF,r3		; xL init = +32767
	movei	#$FFFF8001,r4		; xR init = -32767
.st_init:
	store	r3,(r1)			; +0: xL
	addq	#16,r1
	store	r4,(r1)			; +16: xR
	addq	#16,r1
	subq	#1,r2
	jr	ne,.st_init
	nop

	; --- Walk all 4 perspective quad edges: V0->V1, V1->V2, V2->V3, V3->V0 ---
	movei	#(GPU_3D+G3D_V0),r20
	movei	#(GPU_3D+G3D_V1),r21
	movei	#.ed1,r26
	movei	#WalkEdge3D,r0
	jump	(r0)
	nop
.ed1:
	movei	#(GPU_3D+G3D_V1),r20
	movei	#(GPU_3D+G3D_V2),r21
	movei	#.ed2,r26
	movei	#WalkEdge3D,r0
	jump	(r0)
	nop
.ed2:
	movei	#(GPU_3D+G3D_V2),r20
	movei	#(GPU_3D+G3D_V3),r21
	movei	#.ed3,r26
	movei	#WalkEdge3D,r0
	jump	(r0)
	nop
.ed3:
	movei	#(GPU_3D+G3D_V3),r20
	movei	#(GPU_3D+G3D_V0),r21
	movei	#.ed_done,r26
	movei	#WalkEdge3D,r0
	jump	(r0)
	nop

.ed_done:
	; --- 4.5C: Wait for Blitter Clear, then plot 24 3D Hyperspace Warp Stars ---
.wait_clr:
	nop
	nop
	nop
	load	(r29),r0
	btst	#0,r0
	jr	eq,.wait_clr
	nop

	movei	#(GPU_3D+G3D_STAR_Z),r0
	load	(r0),r20		; r20 = star_z
	moveq	#0,r1			; i = 0..47
	movei	#SCR_STRIDE,r21
	movei	#.star_lp,r22
	movei	#.star_nxt,r23
.star_lp:
	; z = ((i*11 - star_z) & 127) + 16  (range 16..143)
	move	r1,r19
	shlq	#3,r19
	add	r1,r19
	add	r1,r19
	add	r1,r19			; i * 11
	sub	r20,r19
	movei	#$7F,r0
	and	r0,r19
	addq	#16,r19			; r19 = z (unsigned > 0)

	; sx0 = ((i*73 + 19) & 255) - 128
	movei	#73,r0
	move	r1,r18
	mult	r0,r18
	addq	#19,r18
	movei	#$FF,r0
	and	r0,r18
	movei	#128,r0
	sub	r0,r18
	shlq	#6,r18			; sx0 << 6
	movei	#.st_px,r27
	movei	#SDiv3D,r0
	jump	(r0)
	nop
.st_px:
	movei	#160,r0
	add	r0,r18
	move	r18,r2			; r2 = px

	; sy0 = ((i*151 + 47) & 255) - 128
	movei	#151,r0
	move	r1,r18
	mult	r0,r18
	movei	#47,r0
	add	r0,r18
	movei	#$FF,r0
	and	r0,r18
	movei	#128,r0
	sub	r0,r18
	shlq	#6,r18			; sy0 << 6
	movei	#.st_py,r27
	movei	#SDiv3D,r0
	jump	(r0)
	nop
.st_py:
	movei	#120,r0
	add	r0,r18
	move	r18,r3			; r3 = py

	; Clip star to [2..317, 2..237]
	cmpq	#2,r2
	jump	mi,(r23)
	nop
	movei	#317,r0
	cmp	r0,r2
	jump	pl,(r23)
	nop
	cmpq	#2,r3
	jump	mi,(r23)
	nop
	movei	#237,r0
	cmp	r0,r3
	jump	pl,(r23)
	nop

	; Star color: bright = 255 - (z << 1), chroma alternates cyan/white/violet
	movei	#255,r4
	move	r19,r0
	shlq	#1,r0
	sub	r0,r4
	cmpq	#15,r4
	jr	pl,.st_bok
	nop
	moveq	#15,r4
.st_bok:
	move	r1,r5
	moveq	#3,r0
	and	r0,r5
	movei	#$8800,r6		; White star default
	cmpq	#1,r5
	jr	ne,.st_c2
	nop
	movei	#$0800,r6		; Icy cyan star
.st_c2:	cmpq	#2,r5
	jr	ne,.st_cok
	nop
	movei	#$4000,r6		; Electric violet star
.st_cok:
	or	r4,r6			; CRY16 star pixel

	mult	r21,r3
	shlq	#1,r2
	add	r2,r3
	add	r25,r3			; ptr in FB_3D
	storew	r6,(r3)
	; Close stars (z < 56) glow as 2x2 warp glints!
	movei	#56,r0
	cmp	r0,r19
	jump	pl,(r23)
	nop
	addq	#2,r3
	storew	r6,(r3)
	subq	#2,r3
	add	r21,r3
	storew	r6,(r3)
	addq	#2,r3
	storew	r6,(r3)

.star_nxt:
	addq	#1,r1
	movei	#24,r0
	cmp	r0,r1
	jump	ne,(r22)
	nop

	; --- 4.5D: Configure Blitter Once for 3D Perspective Texture-Mapped Spans ---
	movei	#A1_BASE,r0
	store	r16,(r0)		; A1 = live 2D arena texture (dst_fb)
	movei	#$00034220,r1		; PITCH1 | PIXEL16 | WID320 | XADDINC
	movei	#A1_FLAGS,r0
	store	r1,(r0)
	movei	#A2_BASE,r0
	store	r25,(r0)		; A2 = 3D output framebuffer (FB_3D)
	movei	#$00014220,r1		; PITCH1 | PIXEL16 | WID320 | XADDPIX
	movei	#A2_FLAGS,r0
	store	r1,(r0)

	; --- Scanline Rasterizer Loop (y = 0..239, 1 fast Blitter span/line!) ---
	moveq	#0,r15			; r15 = y (0..239)
	movei	#SCAN_TABLE,r28		; r28 = current scanline edge entry
	movei	#$01800801,r30		; SRCEN | DSTA2 (bit 11!) | LFU_REPLACE
	movei	#$0000FFFF,r31		; 16-bit fractional mask

.scan_yloop:
	move	r28,r0
	load	(r0),r1			; r1 = xL
	movei	#$7FFF,r9
	cmp	r9,r1			; Early skip empty black-space scanlines (saves 7 DRAM reads!)
	movei	#.scan_next,r9
	jump	eq,(r9)
	nop
	addq	#4,r0
	load	(r0),r2			; r2 = uzL
	addq	#4,r0
	load	(r0),r3			; r3 = vzL
	addq	#4,r0
	load	(r0),r4			; r4 = wL
	addq	#4,r0
	load	(r0),r5			; r5 = xR
	addq	#4,r0
	load	(r0),r6			; r6 = uzR
	addq	#4,r0
	load	(r0),r7			; r7 = vzR
	addq	#4,r0
	load	(r0),r8			; r8 = wR

	; Reject empty / offscreen / zero-w scanlines
	movei	#.scan_next,r0
	cmp	r5,r1			; xL >= xR?
	jump	pl,(r0)
	nop
	cmpq	#0,r5			; xR <= 0?
	jump	mi,(r0)
	nop
	movei	#320,r9
	cmp	r9,r1			; xL >= 320?
	jump	pl,(r0)
	nop
	cmpq	#0,r4			; wL == 0?
	jump	eq,(r0)
	nop
	cmpq	#0,r8			; wR == 0?
	jump	eq,(r0)
	nop

	; Compute exact perspective endpoints (uL, vL) and (uR, vR) in 16.16 fixed point:
	; u = ((uz << 7) / w) << 9
	shlq	#7,r2
	div	r4,r2
	shlq	#9,r2			; r2 = uL (16.16)

	shlq	#7,r3
	div	r4,r3
	shlq	#9,r3			; r3 = vL (16.16)

	shlq	#7,r6
	div	r8,r6
	shlq	#9,r6			; r6 = uR (16.16)

	shlq	#7,r7
	div	r8,r7
	shlq	#9,r7			; r7 = vR (16.16)

	; Kick single hardware Blitter span (xL, uL, vL) -> (xR, uR, vR)
	; BlitSpan inputs: r1=x0, r2=x1, r3=u0, r4=v0, r6=u1, r7=v1, r26=ret
	move	r3,r4			; v0 = vL
	move	r2,r3			; u0 = uL
	move	r5,r2			; x1 = xR
	movei	#.scan_next,r26
	movei	#BlitSpan3D,r0
	jump	(r0)
	nop

.scan_next:
	addq	#32,r28			; Next SCAN_TABLE row
	addq	#1,r15
	movei	#SCR_H,r0
	cmp	r0,r15
	movei	#.scan_yloop,r0
	jump	ne,(r0)
	nop

	; Wait for final Blitter span to finish before signalling GCMD_DONE = 1!
.wait_end3d:
	nop
	nop
	nop
	load	(r29),r0
	btst	#0,r0
	jr	eq,.wait_end3d
	nop
	movei	#Stage5_Done,r0
	jump	(r0)
	nop

; =============================================================================
; SDiv3D — Signed 32-bit Divide: r18 = signed(r18) / unsigned(r19 > 0)
; Return address in r27; clobbers r0 only!
; =============================================================================
SDiv3D:
	moveq	#0,r0
	cmpq	#0,r18
	jr	pl,.sd_pos
	nop
	neg	r18
	moveq	#1,r0
.sd_pos:
	div	r19,r18
	cmpq	#0,r0
	jr	eq,.sd_done
	nop
	neg	r18
.sd_done:
	jump	(r27)
	nop

; =============================================================================
; WalkEdge3D — Perspective Edge Walker (r20=VertA, r21=VertB, r26=ret)
; Updates SCAN_TABLE (r28) left/right bounds for y in [0..239]
; =============================================================================
WalkEdge3D:
	; Load yA, yB
	move	r20,r0
	addq	#4,r0
	load	(r0),r1			; yA
	move	r21,r0
	addq	#4,r0
	load	(r0),r2			; yB
	cmp	r1,r2
	jump	eq,(r26)		; Horizontal edge -> skip
	nop
	jr	pl,.we_ord
	nop
	; Swap r20 <-> r21 so yA < yB
	move	r20,r0
	move	r21,r20
	move	r0,r21
	move	r1,r0
	move	r2,r1
	move	r0,r2
.we_ord:
	move	r2,r19
	sub	r1,r19			; r19 = dy (> 0)

	; Load VertA: xA, wA, uA, vA -> compute uzA, vzA
	load	(r20),r3		; xA
	move	r20,r0
	addq	#8,r0
	load	(r0),r9			; wA
	addq	#4,r0
	load	(r0),r12		; uvA
	move	r12,r5
	shrq	#16,r5			; uA
	movei	#$FFFF,r0
	and	r0,r12			; vA
	mult	r9,r5			; r5 = uzA = uA * wA
	move	r12,r7
	mult	r9,r7			; r7 = vzA = vA * wA

	; Load VertB: xB, wB, uB, vB -> compute uzB, vzB
	load	(r21),r4		; xB
	move	r21,r0
	addq	#8,r0
	load	(r0),r10		; wB
	addq	#4,r0
	load	(r0),r12		; uvB
	move	r12,r6
	shrq	#16,r6			; uB
	movei	#$FFFF,r0
	and	r0,r12			; vB
	mult	r10,r6			; r6 = uzB = uB * wB
	move	r12,r8
	mult	r10,r8			; r8 = vzB = vB * wB

	; dx = ((xB - xA) << 16) / dy
	move	r4,r18
	sub	r3,r18
	shlq	#16,r18
	movei	#.we_dx,r27
	movei	#SDiv3D,r0
	jump	(r0)
	nop
.we_dx:
	move	r18,r4			; r4 = dx (16.16)
	shlq	#16,r3
	movei	#$8000,r0
	add	r0,r3			; r3 = x_cur = (xA << 16) + 0.5

	; duz = (uzB - uzA) / dy
	move	r6,r18
	sub	r5,r18
	movei	#.we_duz,r27
	movei	#SDiv3D,r0
	jump	(r0)
	nop
.we_duz:
	move	r18,r6			; r6 = duz

	; dvz = (vzB - vzA) / dy
	move	r8,r18
	sub	r7,r18
	movei	#.we_dvz,r27
	movei	#SDiv3D,r0
	jump	(r0)
	nop
.we_dvz:
	move	r18,r8			; r8 = dvz

	; dw = ((wB - wA) << 8) / dy  (24.8 fixed point for smooth perspective!)
	move	r10,r18
	sub	r9,r18
	shlq	#8,r18
	movei	#.we_dw,r27
	movei	#SDiv3D,r0
	jump	(r0)
	nop
.we_dw:
	move	r18,r10			; r10 = dw (24.8)
	shlq	#8,r9			; r9 = w_cur (24.8)

	movei	#SCR_H,r11
	movei	#.we_loop,r27
.we_loop:
	; Only write SCAN_TABLE if 0 <= y < 240
	movei	#.we_step,r0
	cmpq	#0,r1
	jump	mi,(r0)
	nop
	cmp	r11,r1
	jump	pl,(r0)
	nop

	move	r3,r12
	sharq	#16,r12			; r12 = px
	move	r9,r13
	shrq	#8,r13			; r13 = w_int

	move	r1,r18
	shlq	#5,r18
	add	r28,r18			; r18 = &SCAN_TABLE[y]

	; Update Left edge if px < xL
	load	(r18),r0
	cmp	r0,r12
	jr	pl,.we_chkR
	nop
	move	r18,r0
	store	r12,(r0)		; xL
	addq	#4,r0
	store	r5,(r0)			; uzL
	addq	#4,r0
	store	r7,(r0)			; vzL
	addq	#4,r0
	store	r13,(r0)		; wL

.we_chkR:
	; Update Right edge if px > xR
	addq	#16,r18
	load	(r18),r0
	cmp	r12,r0			; xR - px < 0 means px > xR!
	jr	pl,.we_step
	nop
	move	r18,r0
	store	r12,(r0)		; xR
	addq	#4,r0
	store	r5,(r0)			; uzR
	addq	#4,r0
	store	r7,(r0)			; vzR
	addq	#4,r0
	store	r13,(r0)		; wR

.we_step:
	add	r4,r3			; x_cur += dx
	add	r6,r5			; uz_cur += duz
	add	r8,r7			; vz_cur += dvz
	add	r10,r9			; w_cur += dw
	addq	#1,r1
	cmp	r2,r1
	jump	ne,(r27)
	nop
	jump	(r26)
	nop

; =============================================================================
; BlitSpan3D — Kick Hardware Blitter Textured Span on scanline r15 (y)
; Inputs: r1=x0, r2=x1, r3=u0(16.16), r4=v0(16.16), r6=u1(16.16), r7=v1(16.16)
; Return: r26. Preserves: r5, r11, r12, r14, r15, r20, r22, r23, r25, r28..r31
; =============================================================================
BlitSpan3D:
	move	r2,r8
	sub	r1,r8			; r8 = len = x1 - x0
	cmpq	#1,r8
	jump	mi,(r26)		; len <= 0 -> skip
	nop

	; du = signed(u1 - u0) / len
	move	r6,r18
	sub	r3,r18
	move	r8,r19
	movei	#.bs_du,r27
	movei	#SDiv3D,r0
	jump	(r0)
	nop
.bs_du:
	move	r18,r17			; r17 = du (16.16)

	; dv = signed(v1 - v0) / len
	move	r7,r18
	sub	r4,r18
	movei	#.bs_dv,r27
	movei	#SDiv3D,r0
	jump	(r0)
	nop
.bs_dv:
	; r18 = dv (16.16)

	; Clip left edge x0 < 0
	cmpq	#0,r1
	jr	pl,.bs_clipR
	nop
.bs_cL:
	add	r17,r3
	add	r18,r4
	addq	#1,r1
	subq	#1,r8
	cmpq	#0,r8
	jump	eq,(r26)
	nop
	cmpq	#0,r1
	jr	mi,.bs_cL
	nop

.bs_clipR:
	; Clip right edge x0 >= 320 or x0 + len > 320
	movei	#320,r0
	cmp	r0,r1
	jump	pl,(r26)
	nop
	move	r1,r9
	add	r8,r9
	cmp	r0,r9
	jr	mi,.bs_pack
	nop
	move	r0,r8
	sub	r1,r8			; len = 320 - x0
	cmpq	#1,r8
	jump	mi,(r26)
	nop

.bs_pack:
	; Clamp u0, v0 >= 0 (rounding safety)
	cmpq	#0,r3
	jr	pl,.bs_uok
	nop
	moveq	#0,r3
.bs_uok:
	cmpq	#0,r4
	jr	pl,.bs_vok
	nop
	moveq	#0,r4
.bs_vok:
	; Pack A1_PIXEL = (int(v0) << 16) | int(u0)  -> r9
	move	r4,r9
	shrq	#16,r9
	shlq	#16,r9
	move	r3,r0
	shrq	#16,r0
	or	r0,r9

	; Pack A1_FPIXEL = (frac(v0) << 16) | frac(u0) -> r10
	move	r4,r10
	shlq	#16,r10
	move	r3,r0
	and	r31,r0
	or	r0,r10

	; Pack A1_INC = (int(dv) << 16) | (int(du) & $FFFF) -> r13
	move	r18,r13
	shrq	#16,r13
	shlq	#16,r13
	move	r17,r0
	shrq	#16,r0
	or	r0,r13

	; Pack A1_FINC = (frac(dv) << 16) | frac(du) -> r21
	move	r18,r21
	shlq	#16,r21
	move	r17,r0
	and	r31,r0
	or	r0,r21

	; Pack A2_PIXEL = (y << 16) | x0 -> r24, B_COUNT = (1 << 16) | len -> r19
	move	r15,r24
	shlq	#16,r24
	or	r1,r24
	movei	#$00010000,r19
	or	r8,r19

	; Wait for Blitter idle, then write span regs & launch!
.bs_wait:
	nop
	nop
	nop
	load	(r29),r0
	btst	#0,r0
	jr	eq,.bs_wait
	nop

	movei	#A1_PIXEL,r0
	store	r9,(r0)
	movei	#A1_FPIXEL,r0
	store	r10,(r0)
	movei	#A1_INC,r0
	store	r13,(r0)
	movei	#A1_FINC,r0
	store	r21,(r0)
	movei	#A2_PIXEL,r0
	store	r24,(r0)
	movei	#B_COUNT,r0
	store	r19,(r0)
	store	r30,(r29)		; Launch Blitter span!
	jump	(r26)
	nop

; =============================================================================
; STAGE 5: Signal Frame Complete & Halt Tom GPU Cleanly
; =============================================================================
Stage5_Done:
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
