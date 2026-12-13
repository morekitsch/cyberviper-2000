; =============================================================================
; game.s — CYBERVIPER 2000 Core Snake Engine, Modes, Combos & Attract Mode
; =============================================================================

	.include "jaguar.inc"
	.include "shared.inc"

	.extern joy_held
	.extern joy_pressed
	.extern frame_counter
	.extern Input_ClearQueue
	.extern Input_PushDir
	.extern Input_PopDir
	.extern hud_dirty
	.extern VoiceTable
	.extern SinTab
	.extern FaceMapTable

	.text

; =============================================================================
; Game_Init — Boot into animated psychedelic Title Screen
; =============================================================================
Game_Init::
	move.l	#$1337C0DE,rng_seed
	move.w	#MODE_WALL,game_mode
	move.w	#FX_NEON_ECHO,fx_zone
	clr.l	score
	clr.l	hi_score
	move.w	#1,combo_mult
	clr.w	combo_timer
	clr.w	fever_timer
	clr.w	spacewarp_timer
	clr.w	spacewarp_cd
	clr.w	spacewarp_unlocked
	clr.w	mute_state
	move.w	#1,spacewarp_en		; 3D Spacewarp enabled by default (toggle with [9]!)
	clr.w	plane_tilt
	clr.w	orbit_phase
	clr.w	bank_x
	clr.w	bank_y
	clr.w	face_amt
	clr.w	face_hold
	clr.w	mouth_smooth
	clr.l	star_z
	clr.l	GPU_3D+G3D_ACTIVE
	clr.l	GPU_3D+G3D_TILT
	clr.l	GPU_EXT+GEXT_FACE_AMT

	; Initialize DSP mailbox (chill title acid groove)
	lea	DSP_CMD,a0
	clr.l	DCMD_SFX_ID(a0)
	clr.l	DCMD_SFX_PARAM(a0)
	clr.l	DCMD_INTENSITY(a0)
	clr.l	DCMD_PLAYING(a0)
	clr.l	DCMD_MUTE(a0)

	bsr	EnterTitleState
	rts

; =============================================================================
; EnterTitleState — Setup attract-mode snake weaving in background
; =============================================================================
EnterTitleState:
	move.w	#STATE_TITLE,game_state
	move.w	#1,hud_dirty
	clr.w	fever_timer
	clr.w	spacewarp_timer
	clr.w	spacewarp_unlocked
	clr.w	ripple_r
	clr.w	ripple_w
	clr.w	ripple_speed
	clr.w	ripple_max
	clr.w	quiet_timer
	move.w	#-1,prev_music_step
	clr.l	DSP_CMD+DCMD_PLAYING
	clr.l	DSP_CMD+DCMD_INTENSITY

	; Seed a calm 12-segment attract snake gliding smoothly behind the menu
	bsr	ClearGrid
	move.w	#12,snake_len
	move.w	#11,snake_head
	move.w	#DIR_RIGHT,snake_dir
	move.w	#8,step_delay
	move.w	#8,step_timer
	lea	SNAKE_RING,a0
	moveq	#11,d0
	moveq	#4,d1			; Start x=4..15, y=16
.init_at:
	move.b	d1,(a0)+
	move.b	#16,(a0)+
	addq.b	#1,d1
	dbra	d0,.init_at

	move.w	#28,food_x
	move.w	#6,food_y
	move.w	#-1,bonus_x
	move.w	#-1,bonus_y
	bsr	SyncGPUCmd
	rts

; =============================================================================
; Game_StartNew — Launch fresh Snake run
; =============================================================================
Game_StartNew:
	bsr	Input_ClearQueue
	bsr	ClearGrid

	move.w	#STATE_PLAYING,game_state
	clr.l	score
	move.w	#1,combo_mult
	clr.w	combo_timer
	clr.w	fever_timer
	clr.w	spacewarp_timer
	clr.w	spacewarp_unlocked
	clr.w	spacewarp_cd
	clr.w	foods_eaten
	move.w	#-1,bonus_x
	move.w	#-1,bonus_y
	clr.w	bonus_timer

	; Initial snake: 5 segments at y=11, x=14..18 moving RIGHT
	move.w	#5,snake_len
	move.w	#4,snake_head
	move.w	#DIR_RIGHT,snake_dir
	move.w	#6,step_delay		; Snappy classic 60 FPS pace (6 -> 3)
	move.w	#6,step_timer
	clr.w	ripple_r
	clr.w	ripple_speed
	clr.w	ripple_max
	clr.w	quiet_timer
	move.w	#-1,prev_music_step

	lea	SNAKE_RING,a0
	moveq	#4,d0
	moveq	#14,d1
.mk_snake:
	move.b	d1,(a0)+
	move.b	#11,(a0)+
	; Mark occupancy grid
	move.w	d1,d2
	moveq	#11,d3
	bsr	GridSet
	addq.b	#1,d1
	dbra	d0,.mk_snake

	bsr	SpawnFood

	; Start driving rave beat & vocal "Jack in." on Jerry DSP! (Full volume immediately!)
	lea	DSP_CMD,a0
	move.l	#256,DCMD_VOL(a0)
	move.l	#1,DCMD_PLAYING(a0)
	clr.l	DCMD_INTENSITY(a0)
	move.l	#SFX_OVERDRIVE,DCMD_SFX_ID(a0)
	move.l	#1,DCMD_SFX_PARAM(a0)
	moveq	#VOX_JACKIN,d0
	bsr	TriggerVoice

	; Spawn celebratory start burst & shockwave ripple at snake head
	move.w	#18,d0
	move.w	#11,d1
	move.w	#44,d2
	move.w	#$08,d3			; Cyan burst
	bsr	RequestBurst
	move.w	#18,d0
	move.w	#11,d1
	move.w	#20,d2			; Ring width
	move.w	#7,d3			; Fast shockwave speed
	move.w	#380,ripple_max
	bsr	TriggerRipple

	move.w	#1,hud_dirty
	bsr	SyncGPUCmd
	rts

; =============================================================================
; Game_Update — Called once per frame (60 Hz) from MainLoop
; =============================================================================
Game_Update::
	; Mix frame counter into PRNG for organic randomness
	move.l	frame_counter,d0
	eor.l	d0,rng_seed

	; --- Global Key: Keypad 1 toggles Audio Mute ---
	move.l	joy_pressed,d0
	btst	#JOY_1,d0
	beq.s	.chk_fx
	eor.w	#1,mute_state
	moveq	#0,d1
	move.w	mute_state,d1
	move.l	d1,DSP_CMD+DCMD_MUTE
	move.w	#1,hud_dirty

	; --- Global Key: Keypad # or Button C cycles Visual FX Zone ---
.chk_fx:
	move.l	joy_pressed,d0
	btst	#JOY_HASH,d0
	bne.s	.do_fx
	btst	#JOY_C,d0
	beq.s	.chk_3d
.do_fx:
	addq.w	#1,fx_zone
	and.w	#3,fx_zone
	move.l	#SFX_TURN,DSP_CMD+DCMD_SFX_ID
	move.w	#1,hud_dirty

	; --- Global Key: Keypad 9 toggles 3D SPACEWARP ON / OFF ---
.chk_3d:
	move.l	joy_pressed,d0
	btst	#JOY_9,d0
	beq.s	.dispatch
	eor.w	#1,spacewarp_en
	tst.w	spacewarp_en
	bne.s	.d3_sfx
	clr.w	spacewarp_timer		; Disabled mid-warp -> smoothly return to flat 2D!
.d3_sfx:
	move.l	#SFX_TURN,DSP_CMD+DCMD_SFX_ID
	move.w	#1,hud_dirty

.dispatch:
	move.w	game_state,d0
	cmp.w	#STATE_TITLE,d0
	bne.s	.d_play
	bsr	UpdateTitle
	bra.s	.post_upd
.d_play:
	cmp.w	#STATE_PLAYING,d0
	bne.s	.d_pause
	bsr	UpdatePlaying
	bra.s	.post_upd
.d_pause:
	cmp.w	#STATE_PAUSED,d0
	bne.s	.d_melt
	bsr	UpdatePaused
	bra.s	.post_upd
.d_melt:
	bsr	UpdateMeltOver
.post_upd:
	bsr	UpdateAIFace
	bsr	Update3DPlane
	rts

; =============================================================================
; UpdateTitle — Animated attract snake + mode toggle + start trigger
; =============================================================================
UpdateTitle:
	move.l	joy_pressed,d0

	; * or Option toggles WALL / WRAP mode
	btst	#JOY_STAR,d0
	bne.s	.tog_mode
	btst	#JOY_OPTION,d0
	beq.s	.chk_start
.tog_mode:
	eor.w	#1,game_mode
	move.l	#SFX_TURN,DSP_CMD+DCMD_SFX_ID
	move.w	#1,hud_dirty

.chk_start:
	; 0, A, or B starts game
	btst	#JOY_0,d0
	bne.s	.go_start
	btst	#JOY_A,d0
	bne.s	.go_start
	btst	#JOY_B,d0
	beq.s	.attract_step
.go_start:
	bsr	Game_StartNew
	rts

.attract_step:
	; Slowly cycle FX zones on title screen every ~6 seconds for demoscene wow
	move.l	frame_counter,d0
	and.l	#$1FF,d0
	bne.s	.move_at
	addq.w	#1,fx_zone
	and.w	#3,fx_zone
	move.w	#1,hud_dirty

.move_at:
	subq.w	#1,step_timer
	bgt	.done_title
	move.w	#8,step_timer		; Smooth, relaxed title attract glide

	; Simple autonomous attract-mode steering toward food_x/food_y (wraps smoothly)
	lea	SNAKE_RING,a0
	move.w	snake_head,d0
	add.w	d0,d0
	moveq	#0,d1
	moveq	#0,d2
	move.b	0(a0,d0.w),d1		; hx
	move.b	1(a0,d0.w),d2		; hy

	; Steer toward food
	cmp.w	food_x,d1
	blt.s	.try_rt
	bgt.s	.try_lt
	cmp.w	food_y,d2
	blt.s	.try_dn
	bgt.s	.try_up
	bra.s	.adv_at
.try_rt:
	cmp.w	#DIR_LEFT,snake_dir
	beq.s	.try_dn
	move.w	#DIR_RIGHT,snake_dir
	bra.s	.adv_at
.try_lt:
	cmp.w	#DIR_RIGHT,snake_dir
	beq.s	.try_up
	move.w	#DIR_LEFT,snake_dir
	bra.s	.adv_at
.try_dn:
	cmp.w	#DIR_UP,snake_dir
	beq.s	.adv_at
	move.w	#DIR_DOWN,snake_dir
	bra.s	.adv_at
.try_up:
	cmp.w	#DIR_DOWN,snake_dir
	beq.s	.adv_at
	move.w	#DIR_UP,snake_dir

.adv_at:
	move.w	snake_dir,d3
	bsr	StepCoordWrap
	; Push new head into ring
	move.w	snake_head,d0
	addq.w	#1,d0
	and.w	#SNAKE_MASK,d0
	move.w	d0,snake_head
	add.w	d0,d0
	move.b	d1,0(a0,d0.w)
	move.b	d2,1(a0,d0.w)

	; If attract snake reached food, quietly relocate food (no chaotic explosions on menu!)
	cmp.w	food_x,d1
	bne.s	.done_title
	cmp.w	food_y,d2
	bne.s	.done_title
	bsr	RandFoodTitle

.done_title:
	bsr	UpdateAmbientRaindrop
	bsr	SyncGPUCmd
	rts

RandFoodTitle:
	bsr	RandByte
	and.w	#$1F,d0
	addq.w	#2,d0			; x in 2..33
	move.w	d0,food_x
	bsr	RandByte
	and.w	#$0F,d0
	addq.w	#3,d0			; y in 3..18
	move.w	d0,food_y
	rts

; =============================================================================
; UpdatePlaying — Active Nokia Keypad Snake Gameplay
; =============================================================================
UpdatePlaying:
	move.l	joy_pressed,d4

	; --- Pause on Keypad 5 or Pause button ---
	btst	#JOY_5,d4
	bne.s	.go_pause
	btst	#JOY_PAUSE,d4
	beq.s	.poll_dirs
.go_pause:
	move.w	#STATE_PAUSED,game_state
	move.w	#1,hud_dirty
	bsr	SyncGPUCmd
	rts

	; --- Poll Nokia Keypad 2/4/6/8 + D-Pad into 2-deep Turn Queue ---
.poll_dirs:
	move.w	snake_dir,d1
	; UP: Keypad 2 or D-Pad Up
	btst	#JOY_2,d4
	bne.s	.q_up
	btst	#JOY_UP,d4
	beq.s	.chk_dn
.q_up:
	moveq	#DIR_UP,d0
	bsr	Input_PushDir

.chk_dn:
	; DOWN: Keypad 8 or D-Pad Down
	btst	#JOY_8,d4
	bne.s	.q_dn
	btst	#JOY_DOWN,d4
	beq.s	.chk_lt
.q_dn:
	moveq	#DIR_DOWN,d0
	bsr	Input_PushDir

.chk_lt:
	; LEFT: Keypad 4 or D-Pad Left
	btst	#JOY_4,d4
	bne.s	.q_lt
	btst	#JOY_LEFT,d4
	beq.s	.chk_rt
.q_lt:
	moveq	#DIR_LEFT,d0
	bsr	Input_PushDir

.chk_rt:
	; RIGHT: Keypad 6 or D-Pad Right
	btst	#JOY_6,d4
	bne.s	.q_rt
	btst	#JOY_RIGHT,d4
	beq.s	.timers
.q_rt:
	moveq	#DIR_RIGHT,d0
	bsr	Input_PushDir

	; --- Combo, Fever, Shockwave Ripple & Bonus Orb Timers ---
.timers:
	bsr	UpdateAmbientRaindrop

.chk_combo_t:
	tst.w	combo_timer
	beq.s	.chk_fever
	subq.w	#1,combo_timer
	bne.s	.chk_fever
	move.w	#1,combo_mult
	move.w	#1,hud_dirty

.chk_fever:
	tst.w	fever_timer
	beq.s	.chk_spacewarp
	subq.w	#1,fever_timer
	; During Overdrive/Turbo, fire pulsing shockwaves every 32 frames!
	move.w	fever_timer,d0
	and.w	#31,d0
	bne.s	.fev_end_chk
	lea	SNAKE_RING,a0
	move.w	snake_head,d0
	add.w	d0,d0
	moveq	#0,d1
	moveq	#0,d2
	move.b	0(a0,d0.w),d1
	move.b	1(a0,d0.w),d2
	move.w	d1,d0
	move.w	d2,d1
	move.w	#28,d2
	move.w	#9,d3
	move.w	#380,ripple_max
	bsr	TriggerRipple
.fev_end_chk:
	tst.w	fever_timer
	bne	.chk_bonus
	move.w	#1,hud_dirty

	; --- Random 3D SPACEWARP Event (separate from fast Overdrive!) ---
.chk_spacewarp:
	tst.w	spacewarp_timer
	beq.s	.sw_wait
	subq.w	#1,spacewarp_timer
	bne	.chk_bonus
	; Spacewarp finished -> roll next frequent random cooldown (6..10.25s = 360..615 frames!)
	bsr	RandByte
	and.w	#$FF,d0
	add.w	#360,d0
	move.w	d0,spacewarp_cd
	move.w	#1,hud_dirty
	bra	.chk_bonus

.sw_wait:
	; Only trigger Spacewarp if enabled, after reaching 3x combo+, and never during fast Overdrive
	tst.w	spacewarp_en
	beq	.chk_bonus
	tst.w	spacewarp_unlocked
	beq	.chk_bonus
	tst.w	fever_timer
	bne	.chk_bonus
	tst.w	spacewarp_cd
	beq.s	.sw_trig
	subq.w	#1,spacewarp_cd
	bne	.chk_bonus
.sw_trig:
	; LAUNCH RANDOM 3D SPACEWARP! (~8 sec bullet-time orbital warp + "Spacewarp!" vocal)
	move.w	#240,spacewarp_timer
	move.l	#SFX_OVERDRIVE,DSP_CMD+DCMD_SFX_ID
	moveq	#VOX_SPACEWARP,d0	; "Spacewarp!"
	bsr	TriggerVoice
	; Cosmic cyan shockwave + star burst from snake head
	lea	SNAKE_RING,a0
	move.w	snake_head,d0
	add.w	d0,d0
	moveq	#0,d1
	moveq	#0,d2
	move.b	0(a0,d0.w),d1
	move.b	1(a0,d0.w),d2
	movem.w	d1-d2,-(a7)
	move.w	d1,d0
	move.w	d2,d1
	move.w	#64,d2
	move.w	#$08,d3			; Electric cyan burst
	bsr	RequestBurst
	movem.w	(a7)+,d1-d2
	move.w	d1,d0
	move.w	d2,d1
	move.w	#28,d2
	moveq	#8,d3
	move.w	#380,ripple_max
	bsr	TriggerRipple
	move.w	#1,hud_dirty

.chk_bonus:
	tst.w	bonus_timer
	beq.s	.update_music
	subq.w	#1,bonus_timer
	bne.s	.update_music
	move.w	#-1,bonus_x
	move.w	#-1,bonus_y

.update_music:
	; Compute DSP music intensity (0..3) from foods_eaten & fever
	moveq	#0,d0
	move.w	foods_eaten,d1
	cmp.w	#4,d1
	blt.s	.m_chk_fev
	moveq	#1,d0
	cmp.w	#10,d1
	blt.s	.m_chk_fev
	moveq	#2,d0
	cmp.w	#18,d1
	blt.s	.m_chk_fev
	moveq	#3,d0
.m_chk_fev:
	tst.w	fever_timer
	beq.s	.m_set
	moveq	#3,d0			; Overdrive maxes out acid synth!
.m_set:
	move.l	d0,DSP_CMD+DCMD_INTENSITY

	; --- Step Timer (Overdrive is ALWAYS a fast turbo rush: step_delay - 2, min 2!) ---
	subq.w	#1,step_timer
	bgt	.sync_done
	move.w	step_delay,d0
	tst.w	fever_timer
	beq.s	.st_reload
	subq.w	#2,d0
	cmp.w	#2,d0
	bge.s	.st_reload
	moveq	#2,d0
.st_reload:
	move.w	d0,step_timer

	; Pop next buffered turn if available
	bsr	Input_PopDir
	tst.w	d1
	beq.s	.no_turn
	move.w	d0,snake_dir
	; Subtle turn chirp SFX
	move.l	#SFX_TURN,DSP_CMD+DCMD_SFX_ID
.no_turn:
	; Compute next head cell (d1.w = nx, d2.w = ny)
	lea	SNAKE_RING,a0
	move.w	snake_head,d0
	add.w	d0,d0
	moveq	#0,d1
	moveq	#0,d2
	move.b	0(a0,d0.w),d1
	move.b	1(a0,d0.w),d2

	move.w	snake_dir,d3
	cmp.w	#MODE_WRAP,game_mode
	beq.s	.do_wrap

	; --- WALL Mode ---
	cmp.w	#DIR_UP,d3
	bne.s	.w_rt
	subq.w	#1,d2
	bmi	TriggerCrash
	bra.s	.check_eat
.w_rt:	cmp.w	#DIR_RIGHT,d3
	bne.s	.w_dn
	addq.w	#1,d1
	cmp.w	#GRID_W,d1
	bge	TriggerCrash
	bra.s	.check_eat
.w_dn:	cmp.w	#DIR_DOWN,d3
	bne.s	.w_lt
	addq.w	#1,d2
	cmp.w	#GRID_H,d2
	bge	TriggerCrash
	bra.s	.check_eat
.w_lt:	subq.w	#1,d1
	bmi	TriggerCrash
	bra.s	.check_eat

.do_wrap:
	bsr	StepCoordWrap

	; Check if next cell contains Food (determines whether tail vacates)
.check_eat:
	moveq	#0,d5			; d5 = grew flag
	cmp.w	food_x,d1
	bne.s	.vacate_tail
	cmp.w	food_y,d2
	bne.s	.vacate_tail
	moveq	#1,d5			; Eating food -> snake grows (tail stays)
	bra.s	.check_self

.vacate_tail:
	; Clear old tail cell in occupancy grid before checking self-collision
	move.w	snake_head,d0
	sub.w	snake_len,d0
	addq.w	#1,d0
	and.w	#SNAKE_MASK,d0
	add.w	d0,d0
	moveq	#0,d6
	moveq	#0,d7
	move.b	0(a0,d0.w),d6
	move.b	1(a0,d0.w),d7
	movem.w	d1-d2,-(a7)
	move.w	d6,d2
	move.w	d7,d3
	bsr	GridClear
	movem.w	(a7)+,d1-d2

.check_self:
	movem.w	d1-d2,-(a7)
	move.w	d1,d2
	move.w	d2,d6			; preserve
	move.w	2(a7),d3		; ny
	bsr	GridGet
	movem.w	(a7)+,d1-d2
	tst.b	d0
	bne	TriggerCrash

	; Advance head in ring buffer and mark occupancy grid
	move.w	snake_head,d0
	addq.w	#1,d0
	and.w	#SNAKE_MASK,d0
	move.w	d0,snake_head
	add.w	d0,d0
	move.b	d1,0(a0,d0.w)
	move.b	d2,1(a0,d0.w)
	movem.w	d1-d2,-(a7)
	move.w	d1,d2
	move.w	2(a7),d3
	bsr	GridSet
	movem.w	(a7)+,d1-d2

	; Handle Food Pickup
	tst.w	d5
	beq	.check_bonus_hit

	; Grow snake (capped at MAX_SNAKE-2)
	cmp.w	#MAX_SNAKE-2,snake_len
	bge.s	.no_grow
	addq.w	#1,snake_len
.no_grow:
	addq.w	#1,foods_eaten

	; Score += 10 * combo_mult (* 2 in Overdrive!)
	moveq	#10,d0
	mulu	combo_mult,d0
	tst.w	fever_timer
	beq.s	.add_sc
	add.l	d0,d0
.add_sc:
	add.l	d0,score
	move.l	score,d0
	cmp.l	hi_score,d0
	ble.s	.hi_ok
	move.l	d0,hi_score
.hi_ok:
	; Bump combo up to x8 and refresh combo timer (3.5 sec = 210 frames)
	cmp.w	#8,combo_mult
	bge.s	.cb_max
	addq.w	#1,combo_mult
.cb_max:
	move.w	#210,combo_timer
	; Reaching 3x combo unlocks Spacewarp and queues the first warp ~1s later!
	tst.w	spacewarp_unlocked
	bne.s	.sw_ul_ok
	cmp.w	#3,combo_mult
	blt.s	.sw_ul_ok
	move.w	#1,spacewarp_unlocked
	move.w	#60,spacewarp_cd	; ~1.0s after hitting 3x -> "Spacewarp!" launches!
.sw_ul_ok:

	; Escalate speed smoothly as foods_eaten rises (6 -> 3 frames/step at 60 FPS)
	move.w	foods_eaten,d0
	lsr.w	#2,d0			; every 4 foods
	moveq	#6,d3
	sub.w	d0,d3
	cmp.w	#3,d3
	bge.s	.spd_ok
	moveq	#3,d3
.spd_ok:
	move.w	d3,step_delay

	; Auto-evolve FX zone every 5 foods + pick milestone / eat semi-robotic voice!
	moveq	#VOX_EAT,d4		; Default voice: "Yes."
	cmp.w	#4,combo_mult
	beq.s	.set_vox_cb
	cmp.w	#8,combo_mult
	bne.s	.chk_zone5
.set_vox_cb:
	moveq	#VOX_COMBO,d4		; "Hyper combo."
.chk_zone5:
	move.w	foods_eaten,d0
	ext.l	d0
	divu	#5,d0
	swap	d0			; remainder
	tst.w	d0
	bne.s	.do_eat_vox
	addq.w	#1,fx_zone
	and.w	#3,fx_zone
	bsr	SpawnBonusOrb
	moveq	#VOX_ZONE,d4		; "Zone shift."
.do_eat_vox:
	move.w	d4,d0
	bsr	TriggerVoice

	; Combo-scaled cascading offscreen particle burst (40..112 sparks!) + Shockwave Ripple!
	movem.w	d1-d2,-(a7)
	move.w	d1,d0
	move.w	d2,d1
	move.w	combo_mult,d2
	mulu	#10,d2
	add.w	#32,d2			; 42..112 particles!
	move.w	#$80,d3
	bsr	RequestBurst
	movem.w	(a7)+,d1-d2

	; Launch expanding shockwave ripple across the entire lava lamp!
	move.w	d1,d0
	move.w	d2,d1
	move.w	combo_mult,d2
	add.w	d2,d2
	add.w	#14,d2			; Ring width grows with combo (16..30 px!)
	moveq	#7,d3
	move.w	#380,ripple_max
	bsr	TriggerRipple

	; Trigger rising combo Eat SFX on Jerry DSP
	moveq	#0,d0
	move.w	combo_mult,d0
	move.l	d0,DSP_CMD+DCMD_SFX_PARAM
	move.l	#SFX_EAT,DSP_CMD+DCMD_SFX_ID

	bsr	SpawnFood
	move.w	#1,hud_dirty
	bra	.sync_done

	; Check Overdrive Bonus Orb Pickup
.check_bonus_hit:
	tst.w	bonus_x
	bmi	.sync_done
	cmp.w	bonus_x,d1
	bne	.sync_done
	cmp.w	bonus_y,d2
	bne	.sync_done

	; Collected OVERDRIVE ORB! (Cancels Spacewarp so Overdrive is always blazing fast!)
	move.w	#-1,bonus_x
	move.w	#-1,bonus_y
	clr.w	bonus_timer
	clr.w	spacewarp_timer
	move.w	#300,fever_timer	; 5 seconds of FAST HYPER OVERDRIVE!
	move.w	#FX_HYPER_WARP,fx_zone

	move.w	#100,d0
	mulu	combo_mult,d0
	add.l	d0,score
	move.l	score,d0
	cmp.l	hi_score,d0
	ble.s	.b_hi_ok
	move.l	d0,hi_score
.b_hi_ok:
	; Collected OVERDRIVE ORB: Massive 96-particle burst + huge Turbo shockwave!
	movem.w	d1-d2,-(a7)
	move.w	d1,d0
	move.w	d2,d1
	move.w	#96,d2
	move.w	#$FF,d3
	bsr	RequestBurst
	movem.w	(a7)+,d1-d2
	move.w	d1,d0
	move.w	d2,d1
	move.w	#32,d2			; Massive wide Overdrive ripple!
	moveq	#9,d3
	move.w	#380,ripple_max
	bsr	TriggerRipple

	move.l	#SFX_OVERDRIVE,DSP_CMD+DCMD_SFX_ID
	moveq	#VOX_OVERDRIVE,d0	; "Overdrive."
	bsr	TriggerVoice
	move.w	#1,hud_dirty

.sync_done:
	bsr	SyncGPUCmd
	rts

; =============================================================================
; TriggerCrash — Enter Melt-O-Vision Game Over with 128-Particle Supernova
; =============================================================================
TriggerCrash:
	move.w	#STATE_MELT_OVER,game_state
	move.w	#35,melt_lock_timer
	clr.w	fever_timer
	clr.w	spacewarp_timer
	move.w	#1,hud_dirty

	; Massive 128-particle offscreen supernova + giant crash ripple!
	lea	SNAKE_RING,a0
	move.w	snake_head,d0
	add.w	d0,d0
	moveq	#0,d1
	moveq	#0,d2
	move.b	0(a0,d0.w),d1
	move.b	1(a0,d0.w),d2
	movem.w	d1-d2,-(a7)
	move.w	d1,d0
	move.w	d2,d1
	move.w	#128,d2
	move.w	#$F0,d3
	bsr	RequestBurst
	movem.w	(a7)+,d1-d2
	move.w	d1,d0
	move.w	d2,d1
	move.w	#36,d2
	moveq	#8,d3
	move.w	#380,ripple_max
	bsr	TriggerRipple

	; Crash boom + "System meltdown." voice + slow down music
	move.l	#SFX_CRASH,DSP_CMD+DCMD_SFX_ID
	moveq	#VOX_MELTDOWN,d0
	bsr	TriggerVoice
	clr.l	DSP_CMD+DCMD_PLAYING
	clr.l	DSP_CMD+DCMD_INTENSITY

	bsr	SyncGPUCmd
	rts

; =============================================================================
; UpdatePaused — Freeze gameplay, allow Resume (5/Pause) or Restart (0)
; =============================================================================
UpdatePaused:
	move.l	joy_pressed,d0
	btst	#JOY_5,d0
	bne.s	.resume
	btst	#JOY_PAUSE,d0
	bne.s	.resume
	btst	#JOY_0,d0
	bne.s	.restart
	bra.s	.done
.resume:
	move.w	#STATE_PLAYING,game_state
	move.w	#1,hud_dirty
	bra.s	.done
.restart:
	bsr	Game_StartNew
	rts
.done:
	bsr	SyncGPUCmd
	rts

; =============================================================================
; UpdateMeltOver — Melt-O-Vision Game Over screen; 0/A/B restarts, * -> Title
; =============================================================================
UpdateMeltOver:
	tst.w	melt_lock_timer
	beq.s	.can_input
	subq.w	#1,melt_lock_timer
	bra.s	.done
.can_input:
	move.l	joy_pressed,d0
	btst	#JOY_0,d0
	bne.s	.re
	btst	#JOY_A,d0
	bne.s	.re
	btst	#JOY_B,d0
	bne.s	.re
	btst	#JOY_STAR,d0
	bne.s	.title
	bra.s	.done
.re:
	bsr	Game_StartNew
	rts
.title:
	bsr	EnterTitleState
	rts
.done:
	bsr	SyncGPUCmd
	rts

; =============================================================================
; TriggerVoice — Trigger semi-robotic female PCM clip d0.w (1..7) on Jerry DSP
; Looks up (ptr.l, len.l) in VoiceTable and writes DCMD_VOX_PTR / DCMD_VOX_LEN
; =============================================================================
TriggerVoice:
	movem.l	d0-d1/a0-a1,-(a7)
	and.w	#$0F,d0
	beq.s	.done
	lsl.w	#3,d0			; 8 bytes per entry (addr.l, len.l)
	lea	VoiceTable,a0
	lea	DSP_CMD,a1
	move.l	0(a0,d0.w),DCMD_VOX_PTR(a1)
	move.l	4(a0,d0.w),DCMD_VOX_LEN(a1)	; Writing non-zero len triggers DSP!
.done:
	movem.l	(a7)+,d0-d1/a0-a1
	rts

; =============================================================================
; SyncGPUCmd — Mirror 68k game state into shared GPU_CMD block ($041000)
; =============================================================================
SyncGPUCmd:
	lea	GPU_CMD,a0
	moveq	#0,d0
	move.w	game_state,d0
	move.l	d0,GCMD_STATE(a0)
	move.w	fx_zone,d0
	move.l	d0,GCMD_FX_MODE(a0)
	move.w	fever_timer,d0
	move.l	d0,GCMD_FEVER(a0)
	move.w	snake_head,d0
	move.l	d0,GCMD_SNAKE_HEAD(a0)
	move.w	snake_len,d0
	move.l	d0,GCMD_SNAKE_LEN(a0)
	move.w	snake_dir,d0
	move.l	d0,GCMD_SNAKE_DIR(a0)

	move.w	food_x,d0
	swap	d0
	move.w	food_y,d0
	move.l	d0,GCMD_FOOD_XY(a0)

	move.w	bonus_x,d0
	swap	d0
	move.w	bonus_y,d0
	move.l	d0,GCMD_BONUS_XY(a0)

	; Sync GPU_EXT shockwave ripple & combo chaos block
	lea	GPU_EXT,a1
	moveq	#0,d0
	move.w	ripple_r,d0
	move.l	d0,GEXT_RIPPLE_R(a1)
	move.l	ripple_xy,GEXT_RIPPLE_XY(a1)
	move.w	ripple_w,d0
	move.l	d0,GEXT_RIPPLE_W(a1)
	move.w	ripple_col,d0
	move.l	d0,GEXT_RIPPLE_COL(a1)
	move.w	combo_mult,d0
	move.l	d0,GEXT_COMBO(a1)
	rts

; =============================================================================
; TriggerRipple — Start expanding lava shockwave at grid (d0.w, d1.w),
; width d2.w, speed d3.w (resets quiet_timer so raindrops yield to real events!)
; =============================================================================
TriggerRipple:
	clr.w	quiet_timer
	lsl.w	#3,d0
	add.w	#ARENA_X+4,d0
	lsl.w	#3,d1
	add.w	#ARENA_Y+4,d1
	swap	d0
	move.w	d1,d0
	move.l	d0,ripple_xy
	move.w	#4,ripple_r
	move.w	d2,ripple_w
	move.w	d3,ripple_speed
	move.l	frame_counter,d0
	lsl.w	#2,d0
	and.w	#$FF,d0
	move.w	d0,ripple_col
	rts

; =============================================================================
; UpdateAmbientRaindrop — Advance active ripple; during quiet lulls (~1.6s+
; with no other ripple), drop a gentle music-synced raindrop into the lava!
; =============================================================================
UpdateAmbientRaindrop:
	movem.l	d0-d4,-(a7)

	; 1. Advance currently active ripple (if any)
	tst.w	ripple_r
	beq.s	.no_active
	move.w	ripple_speed,d0
	add.w	d0,ripple_r
	move.w	ripple_r,d0
	cmp.w	ripple_max,d0
	blt	.done
	clr.w	ripple_r
	bra	.done

	; 2. No ripple active -> increment quiet lull counter
.no_active:
	addq.w	#1,quiet_timer
	cmp.w	#16,quiet_timer		; Brief ~0.25s breath between raindrops!
	blt	.done

	; 3. Sync raindrop cleanly to Acid 303 kick beats (DCMD_STEP == 0, 4, 8, or 12)
	move.l	DSP_CMD+DCMD_STEP,d0
	cmp.w	prev_music_step,d0
	beq	.done
	move.w	d0,prev_music_step
	and.w	#3,d0
	bne	.done

.spawn_drop:
	; Pick random puddle spot comfortably inside arena (gx=4..31, gy=3..18)
	bsr	RandByte
	and.l	#$000000FF,d0
	divu	#28,d0
	swap	d0
	addq.w	#4,d0
	move.w	d0,d4			; gx

	bsr	RandByte
	and.l	#$000000FF,d0
	divu	#16,d0
	swap	d0
	addq.w	#3,d0
	move.w	d0,d1			; gy

	; Delicate puddle ripple (thin width=10, smooth speed=5, fades at r=160)
	move.w	d4,d0
	move.w	#10,d2
	moveq	#5,d3
	move.w	#160,ripple_max
	bsr	TriggerRipple

	; Light 18-spark raindrop splash right at the impact point (gameplay only, calm on title!)
	cmp.w	#STATE_PLAYING,game_state
	bne.s	.done
	move.w	d4,d0
	move.w	#18,d2
	move.l	frame_counter,d3
	and.w	#$FF,d3
	bsr	RequestBurst

.done:
	movem.l	(a7)+,d0-d4
	rts

; =============================================================================
; RequestBurst — Ask Tom GPU to spawn d2.w particles at grid (d0.w, d1.w), color d3.w
; =============================================================================
RequestBurst:
	lea	GPU_CMD,a1
	lsl.w	#3,d0			; gx * 8
	add.w	#ARENA_X+4,d0
	lsl.w	#3,d1			; gy * 8
	add.w	#ARENA_Y+4,d1
	swap	d0
	move.w	d1,d0
	move.l	d0,GCMD_SPAWN_XY(a1)
	and.l	#$FF,d3
	move.l	d3,GCMD_SPAWN_COL(a1)
	and.l	#$FFFF,d2
	move.l	d2,GCMD_SPAWN_REQ(a1)
	rts

; =============================================================================
; StepCoordWrap — Step (d1.w, d2.w) in direction d3.w with toroidal wrap
; =============================================================================
StepCoordWrap:
	cmp.w	#DIR_UP,d3
	bne.s	.rt
	subq.w	#1,d2
	bpl.s	.ok
	move.w	#GRID_H-1,d2
	rts
.rt:	cmp.w	#DIR_RIGHT,d3
	bne.s	.dn
	addq.w	#1,d1
	cmp.w	#GRID_W,d1
	blt.s	.ok
	moveq	#0,d1
	rts
.dn:	cmp.w	#DIR_DOWN,d3
	bne.s	.lt
	addq.w	#1,d2
	cmp.w	#GRID_H,d2
	blt.s	.ok
	moveq	#0,d2
	rts
.lt:	subq.w	#1,d1
	bpl.s	.ok
	move.w	#GRID_W-1,d1
.ok:	rts

; =============================================================================
; SpawnFood / SpawnBonusOrb — Find unoccupied cell via PRNG + linear fallback
; =============================================================================
SpawnFood:
	movem.l	d0-d3,-(a7)
	moveq	#31,d1			; Up to 32 random attempts
.try:
	bsr	RandByte
	and.l	#$000000FF,d0		; Clear upper 24 bits before 32/16 divu!
	divu	#GRID_W,d0
	swap	d0
	move.w	d0,d2			; gx (0..GRID_W-1)

	bsr	RandByte
	and.l	#$000000FF,d0		; Clear upper 24 bits before 32/16 divu!
	divu	#GRID_H,d0
	swap	d0
	move.w	d0,d3			; gy (0..GRID_H-1)

	bsr	GridGet
	tst.b	d0
	beq.s	.found
	dbra	d1,.try

	; Fallback linear scan
	moveq	#0,d3
.sy:	moveq	#0,d2
.sx:	bsr	GridGet
	tst.b	d0
	beq.s	.found
	addq.w	#1,d2
	cmp.w	#GRID_W,d2
	blt.s	.sx
	addq.w	#1,d3
	cmp.w	#GRID_H,d3
	blt.s	.sy
.found:
	move.w	d2,food_x
	move.w	d3,food_y
	movem.l	(a7)+,d0-d3
	rts

SpawnBonusOrb:
	movem.l	d0-d3,-(a7)
	moveq	#15,d1
.try:
	bsr	RandByte
	and.l	#$000000FF,d0
	divu	#GRID_W,d0
	swap	d0
	move.w	d0,d2
	bsr	RandByte
	and.l	#$000000FF,d0
	divu	#GRID_H,d0
	swap	d0
	move.w	d0,d3
	cmp.w	food_x,d2
	bne.s	.chk
	cmp.w	food_y,d3
	beq.s	.next
.chk:
	bsr	GridGet
	tst.b	d0
	beq.s	.ok
.next:
	dbra	d1,.try
	bra.s	.done
.ok:
	move.w	d2,bonus_x
	move.w	d3,bonus_y
	move.w	#480,bonus_timer	; 8 seconds
.done:
	movem.l	(a7)+,d0-d3
	rts

; =============================================================================
; Occupancy Grid Helpers (36 x 24 = 864 bytes)
; d2.w = gx, d3.w = gy
; =============================================================================
ClearGrid:
	lea	occ_grid,a1
	move.w	#(GRID_W*GRID_H/4)-1,d0
	moveq	#0,d1
.lp:	move.l	d1,(a1)+
	dbra	d0,.lp
	rts

GridSet:
	movem.l	d0/a1,-(a7)
	move.w	d3,d0
	mulu	#GRID_W,d0
	add.w	d2,d0
	lea	occ_grid,a1
	move.b	#1,0(a1,d0.w)
	movem.l	(a7)+,d0/a1
	rts

GridClear:
	movem.l	d0/a1,-(a7)
	move.w	d3,d0
	mulu	#GRID_W,d0
	add.w	d2,d0
	lea	occ_grid,a1
	clr.b	0(a1,d0.w)
	movem.l	(a7)+,d0/a1
	rts

GridGet:
	move.l	a1,-(a7)
	move.w	d3,d0
	mulu	#GRID_W,d0
	add.w	d2,d0
	lea	occ_grid,a1
	move.b	0(a1,d0.w),d0
	move.l	(a7)+,a1
	rts

; =============================================================================
; RandByte — Fast 32-bit xorshift PRNG -> returns byte in d0.b (preserves d1!)
; =============================================================================
RandByte:
	move.l	d1,-(a7)
	move.l	rng_seed,d0
	move.l	d0,d1
	lsl.l	#7,d1
	eor.l	d1,d0
	move.l	d0,d1
	lsr.l	#8,d1
	lsr.l	#1,d1
	eor.l	d1,d0
	move.l	d0,d1
	lsl.l	#8,d1
	eor.l	d1,d0
	move.l	d0,rng_seed
	move.l	(a7)+,d1
	rts

; =============================================================================
; UpdateAIFace — Drive 90s Cyber-AI Lava Morph & Real Amplitude Lip-Sync!
; Reads DSP_CMD+DCMD_VOX_ENV ($100|peak_amp while speaking, 0 when silent),
; smoothly morphs face_amt 0->255->0, and selects FaceMap0..3 for her lips!
; =============================================================================
UpdateAIFace:
	movem.l	d0-d2/a0-a1,-(a7)

	move.l	DSP_CMD+DCMD_VOX_ENV,d0
	btst	#8,d0
	beq.s	.silent

	; --- Voice actively speaking: subtly emerge (max 166/256 ≈ 65% visibility!) ---
	move.w	face_amt,d1
	add.w	#28,d1
	cmp.w	#166,d1
	ble.s	.fa_up
	move.w	#166,d1
.fa_up:
	move.w	d1,face_amt
	move.w	#4,face_hold		; Brief 4-frame breath, then rapid melt back into lava!

	; Smooth instantaneous speech loudness (0..127) for organic lip-sync
	and.w	#$7F,d0
	add.w	mouth_smooth,d0
	lsr.w	#1,d0
	move.w	d0,mouth_smooth
	bra.s	.pick_mouth

.silent:
	; Voice finished -> close lips smoothly, linger briefly, then melt back into lava!
	move.w	mouth_smooth,d0
	lsr.w	#1,d0
	move.w	d0,mouth_smooth

	tst.w	face_hold
	beq.s	.melt_away
	subq.w	#1,face_hold
	bra.s	.pick_mouth

.melt_away:
	move.w	face_amt,d1
	sub.w	#22,d1			; Snappy ~0.12s dissolve back into molten lava!
	bpl.s	.fa_dn
	moveq	#0,d1
.fa_dn:
	move.w	d1,face_amt

.pick_mouth:
	; Quantize mouth_smooth (0..127) -> lip-sync frame 0..3 (closed/slight/open/wide)
	move.w	mouth_smooth,d0
	moveq	#0,d2
	cmp.w	#14,d0
	blt.s	.m_ok
	moveq	#1,d2
	cmp.w	#34,d0
	blt.s	.m_ok
	moveq	#2,d2
	cmp.w	#64,d0
	blt.s	.m_ok
	moveq	#3,d2
.m_ok:
	lsl.w	#2,d2
	lea	FaceMapTable,a0
	lea	GPU_EXT,a1
	move.l	0(a0,d2.w),GEXT_FACE_PTR(a1)
	moveq	#0,d0
	move.w	face_amt,d0
	move.l	d0,GEXT_FACE_AMT(a1)

	movem.l	(a7)+,d0-d2/a0-a1
	rts

; =============================================================================
; Update3DPlane — Smooth 3-Axis Orbital Pivot & Perspective Projection for
;                 Overdrive (fever_timer > 0) or Keypad [9] 3D Preview
; Writes 4 projected corners (sx, sy, w=2^22/Z, uv) into GPU_3D ($0410A0)
; =============================================================================
Update3DPlane:
	movem.l	d0-d7/a0-a3,-(a7)

	; Determine target tilt (0 = flat 2D, 256 = full 3D orbital pivot)
	moveq	#0,d1
	cmp.w	#STATE_MELT_OVER,game_state
	beq.s	.ease_tilt		; Melt-O-Vision always drips flat cleanly
	tst.w	spacewarp_timer
	beq.s	.ease_tilt
.want_3d:
	move.w	#256,d1

.ease_tilt:
	move.w	plane_tilt,d0
	cmp.w	d1,d0
	beq.s	.tilt_ok
	blt.s	.tilt_up
	subq.w	#8,d0
	bpl.s	.tilt_st
	moveq	#0,d0
	bra.s	.tilt_st
.tilt_up:
	addq.w	#8,d0
	cmp.w	#256,d0
	ble.s	.tilt_st
	move.w	#256,d0
.tilt_st:
	move.w	d0,plane_tilt
.tilt_ok:
	tst.w	d0
	bne.s	.do_3d
	; Completely flat -> skip 3D stage on Tom GPU!
	clr.l	GPU_3D+G3D_ACTIVE
	clr.l	GPU_3D+G3D_TILT
	movem.l	(a7)+,d0-d7/a0-a3
	rts

.do_3d:
	; Advance orbital phase & hyperspace stars (freeze when paused!)
	cmp.w	#STATE_PAUSED,game_state
	beq.s	.no_adv
	addq.w	#1,orbit_phase
	addq.l	#3,star_z

	; Ease snake-reactive banking toward current snake heading
	moveq	#0,d2			; target bank_x
	moveq	#0,d3			; target bank_y
	move.w	snake_dir,d4
	cmp.w	#DIR_RIGHT,d4
	bne.s	.bk_lt
	move.w	#48,d2
	bra.s	.bk_ease
.bk_lt:	cmp.w	#DIR_LEFT,d4
	bne.s	.bk_up
	move.w	#-48,d2
	bra.s	.bk_ease
.bk_up:	cmp.w	#DIR_UP,d4
	bne.s	.bk_dn
	move.w	#32,d3
	bra.s	.bk_ease
.bk_dn:	move.w	#-32,d3
.bk_ease:
	move.w	bank_x,d4
	cmp.w	d2,d4
	beq.s	.bkx_ok
	blt.s	.bkx_p
	subq.w	#4,d4
	bra.s	.bkx_ok
.bkx_p:	addq.w	#4,d4
.bkx_ok:
	move.w	d4,bank_x

	move.w	bank_y,d4
	cmp.w	d3,d4
	beq.s	.bky_ok
	blt.s	.bky_p
	subq.w	#4,d4
	bra.s	.bky_ok
.bky_p:	addq.w	#4,d4
.bky_ok:
	move.w	d4,bank_y

.no_adv:
	lea	SinTab,a2
	lea	SinTab+128,a3		; CosTab = SinTab + 128 bytes (68k d8(An,Xn) max is +127!)
	move.w	plane_tilt,d7		; d7.w = tilt (1..256)
	move.w	orbit_phase,d6

	; --- 1. Pitch angle rx (base ~28 deg + gentle bob + snake up/down lean) ---
	move.w	d6,d0
	add.w	d0,d0
	and.w	#$FF,d0
	add.w	d0,d0
	move.w	0(a2,d0.w),d1		; -127..+127
	asr.w	#5,d1			; -4..+3
	add.w	#20,d1			; base pitch ~28 deg
	move.w	bank_y,d2
	asr.w	#3,d2			; -4..+4
	add.w	d2,d1
	muls	d7,d1
	asr.l	#8,d1			; rx scaled by tilt/256
	and.w	#$FF,d1
	add.w	d1,d1
	move.w	0(a2,d1.w),m_sx		; sin(rx)
	move.w	0(a3,d1.w),m_cx		; cos(rx)

	; --- 2. Yaw angle ry (smooth +/-25 deg orbital pivot in space) ---
	move.w	d6,d0
	move.w	d6,d1
	lsr.w	#1,d1
	add.w	d1,d0			; orbit_phase * 1.5
	and.w	#$FF,d0
	add.w	d0,d0
	move.w	0(a2,d0.w),d1		; -127..+127
	muls	#18,d1
	asr.l	#7,d1			; -18..+18 (~ +/-25 deg)
	muls	d7,d1
	asr.l	#8,d1			; ry scaled by tilt/256
	and.w	#$FF,d1
	add.w	d1,d1
	move.w	0(a2,d1.w),m_sy		; sin(ry)
	move.w	0(a3,d1.w),m_cy		; cos(ry)

	; --- 3. Roll angle rz (gentle +/-12 deg rock + reactive snake banking!) ---
	move.w	d6,d0
	add.w	d0,d0
	add.w	#64,d0
	and.w	#$FF,d0
	add.w	d0,d0
	move.w	0(a2,d0.w),d1		; -127..+127
	muls	#9,d1
	asr.l	#7,d1			; -9..+9 (~ +/-12.5 deg)
	move.w	bank_x,d2
	asr.w	#3,d2			; -6..+6 (~ +/-8 deg reactive bank)
	add.w	d2,d1
	muls	d7,d1
	asr.l	#8,d1			; rz scaled by tilt/256
	and.w	#$FF,d1
	add.w	d1,d1
	move.w	0(a2,d1.w),m_sz		; sin(rz)
	move.w	0(a3,d1.w),m_cz		; cos(rz)

	; --- 4. Compute rotated basis vectors R=(Rx,Ry,Rz) and D=(Dx,Dy,Dz) ---
	; R = Rz * Ry * (127, 0, 0)
	move.w	m_cy,d0
	muls	m_cz,d0
	asr.l	#7,d0
	move.w	d0,m_rx

	move.w	m_cy,d0
	muls	m_sz,d0
	asr.l	#7,d0
	move.w	d0,m_ry

	move.w	m_sy,d0
	neg.w	d0
	move.w	d0,m_rz

	; D = Rz * Ry * Rx * (0, 127, 0)
	; D1 = (0, cx, -sx); D2 = ((-sx*sy)>>7, cx, (-sx*cy)>>7)
	move.w	m_sx,d4
	neg.w	d4			; d4 = -sx
	move.w	d4,d0
	muls	m_sy,d0
	asr.l	#7,d0			; d0 = D2x
	move.w	m_cx,d1			; d1 = D2y
	move.w	d4,d2
	muls	m_cy,d2
	asr.l	#7,d2
	move.w	d2,m_dz			; Dz = D2z

	; Dx = (D2x*cz - D2y*sz) >> 7
	move.w	d0,d2
	muls	m_cz,d2
	move.w	d1,d3
	muls	m_sz,d3
	sub.l	d3,d2
	asr.l	#7,d2
	move.w	d2,m_dx

	; Dy = (D2x*sz + D2y*cz) >> 7
	move.w	d0,d2
	muls	m_sz,d2
	move.w	d1,d3
	muls	m_cz,d3
	add.l	d3,d2
	asr.l	#7,d2
	move.w	d2,m_dy

	; --- 5. Camera distance Z_cam (254 flat -> 384 tilted, pulses on 909 kick!) ---
	move.w	#130,d0
	muls	d7,d0
	asr.l	#8,d0
	add.w	#254,d0
	move.l	DSP_CMD+DCMD_BEAT_PULSE,d1
	mulu	d7,d1
	lsr.l	#8,d1
	lsr.l	#4,d1			; 0..15 kick zoom pulse
	sub.w	d1,d0
	move.w	d0,m_zcam

	; --- 6. Project 4 arena plane corners into GPU_3D ($0410A0) ---
	lea	GPU_3D,a3
	moveq	#0,d0
	move.w	d7,d0
	move.l	d0,G3D_TILT(a3)
	move.l	star_z,G3D_STAR_Z(a3)

	; V0: Top-Left (-160, -120) -> (u=1, v=1)
	lea	G3D_V0(a3),a0
	move.w	#-160,d0
	move.w	#-120,d1
	move.l	#((1<<16)|1),d2
	bsr	ProjectCorner

	; V1: Top-Right (+160, -120) -> (u=318, v=1)
	lea	G3D_V1(a3),a0
	move.w	#160,d0
	move.w	#-120,d1
	move.l	#((318<<16)|1),d2
	bsr	ProjectCorner

	; V2: Bottom-Right (+160, +120) -> (u=318, v=238)
	lea	G3D_V2(a3),a0
	move.w	#160,d0
	move.w	#120,d1
	move.l	#((318<<16)|238),d2
	bsr	ProjectCorner

	; V3: Bottom-Left (-160, +120) -> (u=1, v=238)
	lea	G3D_V3(a3),a0
	move.w	#-160,d0
	move.w	#120,d1
	move.l	#((1<<16)|238),d2
	bsr	ProjectCorner

	move.l	#1,G3D_ACTIVE(a3)
	movem.l	(a7)+,d0-d7/a0-a3
	rts

; ProjectCorner: d0.w=lx, d1.w=ly, d2.l=(u<<16)|v, a0=dest vertex (4 longs)
ProjectCorner:
	; X = (lx*Rx + ly*Dx) >> 7
	move.w	d0,d3
	muls	m_rx,d3
	move.w	d1,d4
	muls	m_dx,d4
	add.l	d4,d3
	asr.l	#7,d3			; d3 = X

	; Y = (lx*Ry + ly*Dy) >> 7
	move.w	d0,d4
	muls	m_ry,d4
	move.w	d1,d5
	muls	m_dy,d5
	add.l	d5,d4
	asr.l	#7,d4			; d4 = Y

	; Z = ((lx*Rz + ly*Dz) >> 7) + Z_cam (clamped >= 128)
	move.w	d0,d5
	muls	m_rz,d5
	move.w	d1,d6
	muls	m_dz,d6
	add.l	d6,d5
	asr.l	#7,d5
	add.w	m_zcam,d5
	cmp.w	#132,d5
	bge.s	.z_ok
	move.w	#132,d5
.z_ok:
	; sx = 160 + (X << 8) / Z
	asl.l	#8,d3
	divs	d5,d3
	ext.l	d3
	add.l	#160,d3
	move.l	d3,(a0)+

	; sy = 120 + (Y << 8) / Z
	asl.l	#8,d4
	divs	d5,d4
	ext.l	d4
	add.l	#120,d4
	move.l	d4,(a0)+

	; w = $00400000 / Z (unsigned 16-bit result: 6,000..32,768)
	move.l	#$00400000,d3
	divu	d5,d3
	and.l	#$0000FFFF,d3
	move.l	d3,(a0)+

	; uv = (u << 16) | v
	move.l	d2,(a0)+
	rts

; =============================================================================
; BSS
; =============================================================================
	.bss
	.even
game_state::		ds.w	1
game_mode::		ds.w	1
fx_zone::		ds.w	1
mute_state::		ds.w	1
score::			ds.l	1
hi_score::		ds.l	1
combo_mult::		ds.w	1
combo_timer:		ds.w	1
fever_timer::		ds.w	1
spacewarp_timer::	ds.w	1
spacewarp_cd:		ds.w	1
spacewarp_unlocked:	ds.w	1
foods_eaten:		ds.w	1
snake_head:		ds.w	1
snake_len:		ds.w	1
snake_dir:		ds.w	1
step_delay:		ds.w	1
step_timer:		ds.w	1
food_x:			ds.w	1
food_y:			ds.w	1
bonus_x:		ds.w	1
bonus_y:		ds.w	1
bonus_timer:		ds.w	1
melt_lock_timer:	ds.w	1
ripple_r:		ds.w	1
ripple_w:		ds.w	1
ripple_speed:		ds.w	1
ripple_max:		ds.w	1
ripple_col:		ds.w	1
quiet_timer:		ds.w	1
prev_music_step:	ds.w	1
spacewarp_en::		ds.w	1
face_amt:		ds.w	1
face_hold:		ds.w	1
mouth_smooth:		ds.w	1
plane_tilt:		ds.w	1
orbit_phase:		ds.w	1
bank_x:			ds.w	1
bank_y:			ds.w	1
m_sx:			ds.w	1
m_cx:			ds.w	1
m_sy:			ds.w	1
m_cy:			ds.w	1
m_sz:			ds.w	1
m_cz:			ds.w	1
m_rx:			ds.w	1
m_ry:			ds.w	1
m_rz:			ds.w	1
m_dx:			ds.w	1
m_dy:			ds.w	1
m_dz:			ds.w	1
m_zcam:			ds.w	1
star_z:			ds.l	1
ripple_xy:		ds.l	1
rng_seed:		ds.l	1
occ_grid:		ds.b	GRID_W*GRID_H

	.end
