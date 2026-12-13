; =============================================================================
; dsp_audio.s — Jerry DSP 32-bit RISC Acid 303 Synth + Semi-Robotic Voice Bank
;
; Zero-interrupt, VBL-servoed 20,774 Hz stereo synth inside Jerry's 8 KB SRAM:
;   - Voice 0: 909 Punchy Kick (drives DCMD_BEAT_PULSE for beat-synced neon grid)
;   - Voice 1: TB-303 Acid Bassline (sawtooth + LFO-swept lowpass filter)
;   - Voice 2: LFSR Crispy 909 Hi-Hat & Snare percussion
;   - Voice 3: Rave Arp Stabs + Priority Game SFX (Turn, Combo Eat Ping, Overdrive, Crash)
;   - Voice 4: Semi-Robotic Female PCM Vocal Streamer (10,387 Hz -> 20,774 Hz 2x interp)
; =============================================================================

	.include "jaguar.inc"
	.include "shared.inc"

; --- DSP Local RAM State Block ($F1BC00, 24 longs indexed via r14: 0..23) ---
DSP_STATE       EQU     $F1BC00
DS_POLL_CNT     EQU     0               ; +0:  Mailbox poll divider
DS_STEP_CNT     EQU     1               ; +4:  Samples left in current 16th step
DS_STEP_IDX     EQU     2               ; +8:  Current sequencer step (0..15)
DS_BAR_CNT      EQU     3               ; +12: Bar counter
DS_PLAYING      EQU     4               ; +16: Cached DCMD_PLAYING
DS_INTENSITY    EQU     5               ; +20: Cached DCMD_INTENSITY (0..3)
DS_MUTE         EQU     6               ; +24: Cached DCMD_MUTE

DS_KICK_PH      EQU     7               ; +28: Kick oscillator phase (32-bit)
DS_KICK_FRQ     EQU     8               ; +32: Kick frequency (sweeps down)
DS_KICK_ENV     EQU     9               ; +36: Kick amplitude envelope (0..$7FFF)

DS_BASS_PH      EQU     10              ; +40: 303 sawtooth phase (32-bit)
DS_BASS_FRQ     EQU     11              ; +44: 303 note phase increment
DS_BASS_ENV     EQU     12              ; +48: 303 envelope
DS_BASS_LP      EQU     13              ; +52: 303 1-pole lowpass filter state
DS_LFO_PH       EQU     14              ; +56: Filter cutoff LFO phase

DS_LFSR         EQU     15              ; +60: 16-bit noise LFSR
DS_NOISE_ENV    EQU     16              ; +64: Hat/snare envelope
DS_NOISE_DEC    EQU     17              ; +68: Noise decay shift

DS_SFX_PH       EQU     18              ; +72: SFX / Arp pulse phase
DS_SFX_FRQ      EQU     19              ; +76: SFX / Arp frequency
DS_SFX_SLIDE    EQU     20              ; +80: SFX pitch slide per sample
DS_SFX_ENV      EQU     21              ; +84: SFX amplitude envelope
DS_SFX_DEC      EQU     22              ; +88: SFX decay shift
DS_SFX_PRIO     EQU     23              ; +92: >0 while game SFX active
DS_VOL          EQU     24              ; +96: Master volume fade-in (0..256)
DS_VOX_PEAK     EQU     25              ; +100: Peak vocal amplitude (0..127) over 128 samples

	.data
	.phrase
DSP_CodeStart::
	.dsp
	.org	D_RAM

; =============================================================================
; DSP_Entry ($F1B000) — Init Local State & Jerry I2S, Enter Self-Paced Loop
; =============================================================================
DSP_Entry::
	movei	#D_FLAGS,r0
	moveq	#0,r1
	store	r1,(r0)
	nop
	nop

	movei	#DSP_STATE,r14
	movei	#DSP_CMD,r15

	; Zero DSP state block (26 longs at $F1BC00)
	move	r14,r0
	moveq	#26,r1
	moveq	#0,r2
.clr_st:
	store	r2,(r0)
	addq	#4,r0
	subq	#1,r1
	jr	ne,.clr_st
	nop

	; Seed noise LFSR & initial timers
	movei	#$ACE1,r0
	store	r0,(r14+DS_LFSR)
	moveq	#1,r0
	store	r0,(r14+DS_STEP_CNT)
	moveq	#1,r0
	store	r0,(r14)		; DS_POLL_CNT = 1
	moveq	#8,r0
	store	r0,(r14+DS_NOISE_DEC)
	moveq	#10,r0
	store	r0,(r14+DS_SFX_DEC)

	; Configure Jerry I2S DAC (SCLK=$13 -> 20,774 Hz stereo, SMODE=$15)
	movei	#SCLK,r0
	moveq	#$13,r1
	store	r1,(r0)
	movei	#SMODE,r0
	movei	#$15,r1
	store	r1,(r0)

	; Permanent loop pointers & Voice 4 PCM vocal streamer state
	movei	#LTXD,r20
	movei	#RTXD,r21
	movei	#DSP_AcidTab,r22
	movei	#DSP_ArpTab,r23
	movei	#DSP_MainLoop,r24
	moveq	#0,r25			; r25 = vox_ptr
	moveq	#0,r26			; r26 = vox_rem (0 = silent)
	moveq	#0,r27			; r27 = vox_phase (0..3)
	moveq	#0,r28			; r28 = vox_word (cached 16-bit DRAM word)
	moveq	#0,r29			; r29 = vox_prev (signed 8-bit)
	moveq	#0,r30			; r30 = vox_curr (signed 8-bit)
	movei	#204,r31		; r31 = cached DCMD_PACE (VBL ISR servo -> 20,774 Hz)

; =============================================================================
; DSP_MainLoop — Runs Continuously at Exact 20,774 Hz
; =============================================================================
DSP_MainLoop:
	; --- 1. Poll 68000 Mailbox (DSP_CMD) every 128 samples (~162 Hz, low DRAM traffic) ---
	load	(r14),r0
	subq	#1,r0
	store	r0,(r14)
	cmpq	#0,r0
	movei	#.step_seq,r1
	jump	ne,(r1)
	nop

	movei	#128,r0
	store	r0,(r14)

	load	(r15+DCMD_PLAYING/4),r1
	store	r1,(r14+DS_PLAYING)
	load	(r15+DCMD_INTENSITY/4),r1
	store	r1,(r14+DS_INTENSITY)
	load	(r15+DCMD_MUTE/4),r1
	store	r1,(r14+DS_MUTE)
	load	(r15+DCMD_VOL/4),r1
	store	r1,(r14+DS_VOL)
	load	(r15+DCMD_PACE/4),r31

	load	(r15+DCMD_ALIVE/4),r1
	addq	#1,r1
	store	r1,(r15+DCMD_ALIVE/4)

	; Publish real-time vocal envelope (0=silent, $100|peak_amp=speaking) for AI face lip-sync!
	moveq	#0,r0
	cmpq	#0,r26
	jr	eq,.pub_env
	nop
	load	(r14+DS_VOX_PEAK),r0
	movei	#$100,r1
	or	r1,r0
.pub_env:
	store	r0,(r15+DCMD_VOX_ENV/4)
	moveq	#0,r0
	store	r0,(r14+DS_VOX_PEAK)

	; Check Semi-Robotic Female Voice PCM trigger from 68000 (DCMD_VOX_LEN > 0)
	load	(r15+DCMD_VOX_LEN/4),r1
	cmpq	#0,r1
	jr	eq,.chk_sfx_cmd
	nop
	load	(r15+DCMD_VOX_PTR/4),r25
	move	r1,r26
	moveq	#0,r0
	store	r0,(r15+DCMD_VOX_LEN/4)
	moveq	#0,r27
	moveq	#0,r29
	moveq	#0,r30

.chk_sfx_cmd:
	; Check Game SFX trigger (Turn, Combo Eat Ping, Overdrive, Crash)
	load	(r15),r1
	cmpq	#0,r1
	movei	#.step_seq,r0
	jump	eq,(r0)
	nop

	moveq	#0,r0
	store	r0,(r15)
	load	(r15+DCMD_SFX_PARAM/4),r2

	cmpq	#SFX_TURN,r1
	movei	#.chk_eat,r0
	jump	ne,(r0)
	nop
	; SFX_TURN: crisp cyber-chirp
	movei	#$14000000,r0
	store	r0,(r14+DS_SFX_FRQ)
	movei	#$00028000,r0
	store	r0,(r14+DS_SFX_SLIDE)
	movei	#$3800,r0
	store	r0,(r14+DS_SFX_ENV)
	moveq	#8,r0
	store	r0,(r14+DS_SFX_DEC)
	moveq	#1,r0
	store	r0,(r14+DS_SFX_PRIO)
	movei	#.step_seq,r0
	jump	(r0)
	nop

.chk_eat:
	cmpq	#SFX_EAT,r1
	movei	#.chk_od,r0
	jump	ne,(r0)
	nop
	; SFX_EAT: bright rising combo item-pickup ping!
	subq	#1,r2
	moveq	#7,r0
	and	r0,r2
	shlq	#2,r2
	move	r23,r3
	add	r2,r3
	load	(r3),r0
	store	r0,(r14+DS_SFX_FRQ)
	movei	#$00018000,r0
	store	r0,(r14+DS_SFX_SLIDE)
	movei	#$7400,r0
	store	r0,(r14+DS_SFX_ENV)
	moveq	#11,r0
	store	r0,(r14+DS_SFX_DEC)
	moveq	#1,r0
	store	r0,(r14+DS_SFX_PRIO)
	movei	#.step_seq,r0
	jump	(r0)
	nop

.chk_od:
	cmpq	#SFX_OVERDRIVE,r1
	movei	#.chk_crash,r0
	jump	ne,(r0)
	nop
	; SFX_OVERDRIVE: sweeping 90s rave synth riser
	movei	#$05000000,r0
	store	r0,(r14+DS_SFX_FRQ)
	movei	#$00022000,r0
	store	r0,(r14+DS_SFX_SLIDE)
	movei	#$7400,r0
	store	r0,(r14+DS_SFX_ENV)
	moveq	#12,r0
	store	r0,(r14+DS_SFX_DEC)
	moveq	#1,r0
	store	r0,(r14+DS_SFX_PRIO)
	movei	#.step_seq,r0
	jump	(r0)
	nop

.chk_crash:
	; SFX_CRASH: sub-bass boom + filtered white noise explosion
	moveq	#0,r0
	store	r0,(r14+DS_KICK_PH)
	movei	#$04800000,r0
	store	r0,(r14+DS_KICK_FRQ)
	movei	#$7FFF,r0
	store	r0,(r14+DS_KICK_ENV)
	movei	#$7FFF,r0
	store	r0,(r14+DS_NOISE_ENV)
	moveq	#12,r0
	store	r0,(r14+DS_NOISE_DEC)
	movei	#$09000000,r0
	store	r0,(r14+DS_SFX_FRQ)
	movei	#$FFFE8000,r0
	store	r0,(r14+DS_SFX_SLIDE)
	movei	#$6800,r0
	store	r0,(r14+DS_SFX_ENV)
	moveq	#12,r0
	store	r0,(r14+DS_SFX_DEC)
	moveq	#1,r0
	store	r0,(r14+DS_SFX_PRIO)

	; =========================================================================
	; 2. 16-Step ACID 303 Sequencer (135..168 BPM)
	; =========================================================================
.step_seq:
	load	(r14+DS_STEP_CNT),r0
	subq	#1,r0
	store	r0,(r14+DS_STEP_CNT)
	cmpq	#0,r0
	movei	#.synth_voices,r1
	jump	ne,(r1)
	nop

	load	(r14+DS_INTENSITY),r4
	movei	#150,r1
	mult	r4,r1
	movei	#2300,r0
	sub	r1,r0
	store	r0,(r14+DS_STEP_CNT)

	load	(r14+DS_STEP_IDX),r2
	load	(r14+DS_PLAYING),r3
	store	r2,(r15+DCMD_STEP/4)

	; --- 4-on-the-floor 909 Kick (beats 0, 4, 8, 12; half-time 0, 8 on title) ---
	move	r2,r0
	moveq	#3,r5
	and	r5,r0
	cmpq	#0,r0
	movei	#.seq_bass,r6
	jump	ne,(r6)
	nop
	cmpq	#0,r3
	jr	ne,.do_kick
	nop
	move	r2,r0
	moveq	#7,r5
	and	r5,r0
	cmpq	#0,r0
	jump	ne,(r6)
	nop
	movei	#$5400,r0
	jr	.trig_kick
	nop
.do_kick:
	movei	#$7800,r0
.trig_kick:
	store	r0,(r14+DS_KICK_ENV)
	moveq	#0,r0
	store	r0,(r14+DS_KICK_PH)
	movei	#$08000000,r0
	store	r0,(r14+DS_KICK_FRQ)
	movei	#255,r0
	store	r0,(r15+DCMD_BEAT_PULSE/4)

	; --- TB-303 Acid Bassline ---
.seq_bass:
	move	r2,r5
	shlq	#2,r5
	move	r22,r6
	add	r5,r6
	load	(r6),r0
	cmpq	#3,r4
	jr	ne,.b_frq_ok
	nop
	load	(r14+DS_BAR_CNT),r5
	btst	#1,r5
	jr	eq,.b_frq_ok
	nop
	shlq	#1,r0
.b_frq_ok:
	store	r0,(r14+DS_BASS_FRQ)
	movei	#$4000,r0
	cmpq	#0,r3
	jr	eq,.b_env
	nop
	movei	#$6400,r0
.b_env:
	store	r0,(r14+DS_BASS_ENV)

	; --- 909 Off-Beat Hi-Hat & Snare ---
	cmpq	#0,r3
	movei	#.seq_adv,r6
	jump	eq,(r6)
	nop
	move	r2,r5
	moveq	#3,r0
	and	r0,r5
	cmpq	#2,r5
	jr	ne,.chk_snare
	nop
	movei	#$3C00,r0
	store	r0,(r14+DS_NOISE_ENV)
	moveq	#8,r0
	store	r0,(r14+DS_NOISE_DEC)
	movei	#.chk_arp,r0
	jump	(r0)
	nop
.chk_snare:
	cmpq	#1,r4
	jr	mi,.chk_arp
	nop
	move	r2,r5
	moveq	#7,r0
	and	r0,r5
	cmpq	#4,r5
	jr	ne,.chk_arp
	nop
	movei	#$5C00,r0
	store	r0,(r14+DS_NOISE_ENV)
	moveq	#10,r0
	store	r0,(r14+DS_NOISE_DEC)

	; --- Rave Arp Synth when Intensity >= 2 & no game SFX ---
.chk_arp:
	movei	#.seq_adv,r6
	cmpq	#2,r4
	jump	mi,(r6)
	nop
	load	(r14+DS_SFX_PRIO),r0
	cmpq	#0,r0
	jump	ne,(r6)
	nop
	btst	#0,r2
	jump	ne,(r6)
	nop
	load	(r14+DS_BAR_CNT),r5
	add	r2,r5
	moveq	#7,r0
	and	r0,r5
	shlq	#2,r5
	move	r23,r6
	add	r5,r6
	load	(r6),r0
	store	r0,(r14+DS_SFX_FRQ)
	moveq	#0,r0
	store	r0,(r14+DS_SFX_SLIDE)
	movei	#$3000,r0
	store	r0,(r14+DS_SFX_ENV)
	moveq	#10,r0
	store	r0,(r14+DS_SFX_DEC)

.seq_adv:
	addq	#1,r2
	moveq	#15,r0
	and	r0,r2
	store	r2,(r14+DS_STEP_IDX)
	cmpq	#0,r2
	jr	ne,.synth_voices
	nop
	load	(r14+DS_BAR_CNT),r5
	addq	#1,r5
	store	r5,(r14+DS_BAR_CNT)

	; =========================================================================
	; 3. Real-Time 5-Voice Synthesis (Kick, 303 Bass, 909 Perc, SFX/Arp, Voices)
	; =========================================================================
.synth_voices:
	load	(r14+DS_MUTE),r0
	cmpq	#0,r0
	jr	eq,.run_mix
	nop
	moveq	#0,r10
	moveq	#0,r11
	movei	#.write_dac,r0
	jump	(r0)
	nop

.run_mix:
	; --- Voice 0: 909 Kick ---
	load	(r14+DS_KICK_ENV),r1
	moveq	#0,r10
	cmpq	#8,r1
	movei	#.v1_bass,r0
	jump	mi,(r0)
	nop
	load	(r14+DS_KICK_PH),r2
	load	(r14+DS_KICK_FRQ),r3
	add	r3,r2
	store	r2,(r14+DS_KICK_PH)
	move	r3,r4
	shrq	#8,r4
	sub	r4,r3
	movei	#$00B00000,r0
	cmp	r0,r3
	jr	pl,.kf_ok
	nop
	move	r0,r3
.kf_ok:
	store	r3,(r14+DS_KICK_FRQ)
	move	r2,r4
	sharq	#17,r4
	abs	r4
	movei	#8192,r0
	sub	r0,r4
	imult	r1,r4
	sharq	#14,r4
	move	r4,r10
	move	r1,r4
	shrq	#10,r4
	addq	#1,r4
	sub	r4,r1
	jr	pl,.ke_ok
	nop
	moveq	#0,r1
.ke_ok:
	store	r1,(r14+DS_KICK_ENV)

	; --- Voice 1: TB-303 Acid Bass (Sawtooth + LFO Lowpass) ---
.v1_bass:
	load	(r14+DS_BASS_ENV),r1
	moveq	#0,r11
	cmpq	#8,r1
	movei	#.v2_noise,r0
	jump	mi,(r0)
	nop
	load	(r14+DS_BASS_PH),r2
	load	(r14+DS_BASS_FRQ),r3
	add	r3,r2
	store	r2,(r14+DS_BASS_PH)
	sharq	#18,r2

	load	(r14+DS_LFO_PH),r4
	movei	#$00004800,r0
	add	r0,r4
	store	r4,(r14+DS_LFO_PH)
	sharq	#24,r4
	abs	r4
	shrq	#1,r4
	load	(r14+DS_INTENSITY),r5
	shlq	#5,r5
	add	r5,r4
	addq	#28,r4

	load	(r14+DS_BASS_LP),r5
	sub	r5,r2
	imult	r4,r2
	sharq	#8,r2
	add	r2,r5
	store	r5,(r14+DS_BASS_LP)

	imult	r1,r5
	sharq	#14,r5
	move	r5,r11

	move	r1,r4
	shrq	#10,r4
	addq	#1,r4
	sub	r4,r1
	jr	pl,.be_ok
	nop
	moveq	#0,r1
.be_ok:
	store	r1,(r14+DS_BASS_ENV)

	; --- Voice 2: LFSR Noise (909 Hat / Snare / Crash) ---
.v2_noise:
	load	(r14+DS_NOISE_ENV),r1
	moveq	#0,r12
	cmpq	#8,r1
	movei	#.v3_sfx,r0
	jump	mi,(r0)
	nop
	load	(r14+DS_LFSR),r2
	move	r2,r3
	shrq	#1,r2
	btst	#0,r3
	jr	eq,.lfsr_ok
	nop
	movei	#$B400,r0
	xor	r0,r2
.lfsr_ok:
	store	r2,(r14+DS_LFSR)
	shlq	#16,r2
	sharq	#19,r2
	imult	r1,r2
	sharq	#14,r2
	move	r2,r12
	load	(r14+DS_NOISE_DEC),r3
	move	r1,r4
	sh	r3,r4
	addq	#1,r4
	sub	r4,r1
	jr	pl,.ne_ok
	nop
	moveq	#0,r1
.ne_ok:
	store	r1,(r14+DS_NOISE_ENV)

	; --- Voice 3: Priority Game SFX (Eat Pings, Turn, Overdrive, Crash) & Rave Arp ---
.v3_sfx:
	load	(r14+DS_SFX_ENV),r1
	moveq	#0,r13
	cmpq	#8,r1
	jr	pl,.do_sfx
	nop
	moveq	#0,r0
	store	r0,(r14+DS_SFX_PRIO)
	movei	#.v4_vox,r0
	jump	(r0)
	nop
.do_sfx:
	load	(r14+DS_SFX_PH),r2
	load	(r14+DS_SFX_FRQ),r3
	load	(r14+DS_SFX_SLIDE),r4
	add	r3,r2
	add	r4,r3
	store	r2,(r14+DS_SFX_PH)
	store	r3,(r14+DS_SFX_FRQ)
	shrq	#30,r2
	cmpq	#0,r2
	jr	eq,.p_hi
	nop
	move	r1,r13
	neg	r13
	sharq	#2,r13
	jr	.sfx_dec
	nop
.p_hi:
	move	r1,r13
	sharq	#1,r13
.sfx_dec:
	load	(r14+DS_SFX_DEC),r3
	move	r1,r4
	sh	r3,r4
	addq	#1,r4
	sub	r4,r1
	jr	pl,.se_ok
	nop
	moveq	#0,r1
.se_ok:
	store	r1,(r14+DS_SFX_ENV)

	; --- Voice 4: Semi-Robotic Female PCM Vocal Streamer (10,387 -> 20,774 Hz 2x interp) ---
.v4_vox:
	moveq	#0,r17
	cmpq	#0,r26
	movei	#.mix_stereo,r0
	jump	eq,(r0)
	nop

	cmpq	#0,r27
	movei	#.vx_p1,r0
	jump	ne,(r0)
	nop
	loadw	(r25),r28
	addq	#2,r25
	move	r30,r29
	move	r28,r30
	shlq	#16,r30
	sharq	#24,r30
	moveq	#1,r27
	move	r29,r17
	add	r30,r17
	shlq	#6,r17
	movei	#.vx_duck,r0
	jump	(r0)
	nop

.vx_p1:
	cmpq	#1,r27
	jr	ne,.vx_p2
	nop
	moveq	#2,r27
	move	r30,r17
	shlq	#7,r17
	movei	#.vx_duck,r0
	jump	(r0)
	nop

.vx_p2:
	cmpq	#2,r27
	jr	ne,.vx_p3
	nop
	move	r30,r29
	move	r28,r30
	shlq	#24,r30
	sharq	#24,r30
	moveq	#3,r27
	move	r29,r17
	add	r30,r17
	shlq	#6,r17
	movei	#.vx_duck,r0
	jump	(r0)
	nop

.vx_p3:
	moveq	#0,r27
	move	r30,r17
	shlq	#7,r17
	subq	#2,r26
	jr	pl,.vx_duck
	nop
	moveq	#0,r26

.vx_duck:
	; Track peak vocal amplitude (0..127) for real syllabic AI lip-sync!
	move	r17,r0
	abs	r0
	shrq	#7,r0
	load	(r14+DS_VOX_PEAK),r1
	cmp	r1,r0
	jr	mi,.vx_pk_ok
	nop
	store	r0,(r14+DS_VOX_PEAK)
.vx_pk_ok:
	; Gently duck 303 bass (~12%) while female vocal speaks so every phrase cuts cleanly!
	move	r11,r0
	sharq	#3,r0
	sub	r0,r11

	; --- 4. Wide Stereo Mix & Hardware 16-bit Signed Saturation ---
.mix_stereo:
	move	r10,r0
	add	r11,r0			; 909 Kick + TB-303 Acid Bass
	add	r17,r0			; Semi-robotic female voice dead-center

	move	r12,r1
	sharq	#2,r1
	move	r12,r2
	sub	r1,r2
	move	r0,r10
	add	r2,r10
	add	r13,r10			; Left: Kick + Bass + Voice + Hats + Pings/Arp
	sat16s	r10

	move	r13,r1
	sharq	#2,r1
	move	r13,r2
	sub	r1,r2
	move	r0,r11
	add	r12,r11
	add	r2,r11			; Right: Kick + Bass + Voice + Hats + Pings/Arp
	sat16s	r11

	; Apply smooth master fade-in volume (0..256) so startup servo lock is 100% seamless
	load	(r14+DS_VOL),r0
	imult	r0,r10
	sharq	#8,r10
	imult	r0,r11
	sharq	#8,r11

.write_dac:
	store	r10,(r20)		; LTXD
	store	r11,(r21)		; RTXD

	; --- 5. VBL-Servoed Exact 20,774.1 Hz Pacing Loop (r31 = DCMD_PACE) ---
	move	r31,r0
.pace:
	subq	#1,r0
	jr	ne,.pace
	nop

	jump	(r24)
	nop

; =============================================================================
; Local Jerry SRAM Note Frequency Tables (20,774 Hz phase increments)
; =============================================================================
	.long
DSP_AcidTab:
	; 16-step TB-303 Acid Techno bassline (A minor)
	dc.l	$00AE48E9, $00AE48E9, $015C91D2, $00AE48E9
	dc.l	$00CF43F6, $00AE48E9, $0136AD1F, $00AE48E9
	dc.l	$00E8BC61, $00AE48E9, $015C91D2, $019E87EC
	dc.l	$0136AD1F, $00AE48E9, $010539D8, $00CF43F6

DSP_ArpTab:
	; 8-note Rave Arp & Combo Pickup Ping scale (A3..E5)
	dc.l	$02B923A4, $033D0FD8, $0414E760, $04DAB47C
	dc.l	$05724748, $067A1FB0, $0745E308, $0829CEC0

DSP_RamEnd::
	.68000
	.data
	.phrase
DSP_CodeEnd::
	.end
