; =============================================================================
; hud.s — Transparent CRY16 Mondo 2000 HUD & Title/Modal Renderer (HUD_FB)
; Color $0000 is hardware-transparent via OP TRANS flag; $0010 is crisp shadow!
; =============================================================================

	.include "jaguar.inc"
	.include "shared.inc"

	.extern Font8x8
	.extern game_state
	.extern game_mode
	.extern fx_zone
	.extern mute_state
	.extern score
	.extern hi_score
	.extern combo_mult
	.extern fever_timer
	.extern spacewarp_timer
	.extern preview_3d

	.text

; =============================================================================
; Hud_Init — Force initial HUD render
; =============================================================================
Hud_Init::
	move.w	#1,hud_dirty
	rts

; =============================================================================
; Hud_Update — Re-render transparent HUD_FB only when hud_dirty != 0
; =============================================================================
Hud_Update::
	tst.w	hud_dirty
	beq.s	.done
	clr.w	hud_dirty

	bsr	Hud_ClearAll

	move.w	game_state,d0
	cmp.w	#STATE_TITLE,d0
	beq	DrawTitleHUD
	cmp.w	#STATE_PLAYING,d0
	beq	DrawPlayingHUD
	cmp.w	#STATE_PAUSED,d0
	beq	DrawPausedHUD
	bra	DrawMeltOverHUD
.done:
	rts

; =============================================================================
; DrawTitleHUD — Mondo 2000 Title Screen + Nokia Keypad Legend
; =============================================================================
DrawTitleHUD:
	; Giant 2x scaled "CYBERVIPER" banner (10 chars * 16px = 160px -> X=80, Y=24)
	lea	str_title1,a0
	move.w	#80,d0
	move.w	#22,d1
	move.w	#CRY_MAGENTA,d2
	bsr	DrawStr2x

	; Giant 2x scaled "2000" (4 chars * 16px = 64px -> X=128, Y=44)
	lea	str_title2,a0
	move.w	#128,d0
	move.w	#44,d1
	move.w	#CRY_CYAN,d2
	bsr	DrawStr2x

	; Subtitle (30 chars * 8 = 240px -> X=40)
	lea	str_sub,a0
	move.w	#40,d0
	move.w	#68,d1
	move.w	#CRY_LIME,d2
	bsr	DrawStr1x

	; Nokia Keypad Control Diagram (27 chars * 8 = 216px -> X=52)
	lea	str_pad_hdr,a0
	move.w	#52,d0
	move.w	#90,d1
	move.w	#CRY_YELLOW,d2
	bsr	DrawStr1x

	lea	str_pad1,a0
	move.w	#112,d0
	move.w	#104,d1
	move.w	#CRY_WHITE,d2
	bsr	DrawStr1x

	lea	str_pad2,a0
	move.w	#84,d0
	move.w	#116,d1
	move.w	#CRY_WHITE,d2
	bsr	DrawStr1x

	lea	str_pad3,a0
	move.w	#112,d0
	move.w	#128,d1
	move.w	#CRY_WHITE,d2
	bsr	DrawStr1x

	; Mode line: "[*] MODE: CYBER WALL"
	lea	str_mode_lbl,a0
	move.w	#72,d0
	move.w	#144,d1
	move.w	#CRY_CYAN,d2
	bsr	DrawStr1x

	cmp.w	#MODE_WRAP,game_mode
	beq.s	.m_wrap
	lea	str_mode_wall,a0
	move.w	#CRY_ORANGE,d2
	bra.s	.m_draw
.m_wrap:
	lea	str_mode_wrap,a0
	move.w	#CRY_LIME,d2
.m_draw:
	move.w	#152,d0
	move.w	#144,d1
	bsr	DrawStr1x

	; FX Zone line: "[#] FX ZONE:  NEON ECHO"
	lea	str_fx_hint,a0
	move.w	#60,d0
	move.w	#156,d1
	move.w	#CRY_HOTPINK,d2
	bsr	DrawStr1x

	bsr	GetZoneStr
	move.w	#164,d0
	move.w	#156,d1
	move.w	#CRY_WHITE,d2
	bsr	DrawStr1x

	; Spacewarp toggle line: "[9] SPACEWARP: OFF / ON"
	lea	str_sw_hint,a0
	move.w	#68,d0
	move.w	#168,d1
	move.w	#CRY_CYAN,d2
	bsr	DrawStr1x

	tst.w	preview_3d
	beq.s	.sw_off
	lea	str_on,a0
	move.w	#CRY_YELLOW,d2
	bra.s	.sw_draw
.sw_off:
	lea	str_off,a0
	move.w	#CRY_SILVER,d2
.sw_draw:
	move.w	#188,d0
	move.w	#168,d1
	bsr	DrawStr1x

	; Start prompt (27 chars * 8 = 216px -> X=52)
	lea	str_start,a0
	move.w	#52,d0
	move.w	#186,d1
	move.w	#CRY_YELLOW,d2
	bsr	DrawStr1x

	; High score if > 0 (15 chars * 8 = 120px -> X=100)
	tst.l	hi_score
	beq.s	.done
	lea	str_hi_lbl,a0
	move.w	#100,d0
	move.w	#198,d1
	move.w	#CRY_SILVER,d2
	bsr	DrawStr1x
	move.l	hi_score,d3
	move.w	#180,d0
	move.w	#198,d1
	move.w	#CRY_WHITE,d2
	bsr	DrawNum5
.done:
	rts

; =============================================================================
; DrawPlayingHUD — Crisp Top Status Bar (Y=6..26) above Arena
; =============================================================================
DrawPlayingHUD:
	; SCORE: 00000
	lea	str_sc_lbl,a0
	move.w	#16,d0
	move.w	#8,d1
	move.w	#CRY_CYAN,d2
	bsr	DrawStr1x

	move.l	score,d3
	move.w	#44,d0
	move.w	#8,d1
	move.w	#CRY_WHITE,d2
	bsr	DrawNum5

	; HI: 00000
	lea	str_hi_s,a0
	move.w	#96,d0
	move.w	#8,d1
	move.w	#CRY_SILVER,d2
	bsr	DrawStr1x

	move.l	hi_score,d3
	move.w	#124,d0
	move.w	#8,d1
	move.w	#CRY_YELLOW,d2
	bsr	DrawNum5

	; Combo xN
	lea	str_x,a0
	move.w	#176,d0
	move.w	#8,d1
	move.w	#CRY_MAGENTA,d2
	bsr	DrawStr1x

	moveq	#0,d3
	move.w	combo_mult,d3
	add.w	#'0',d3
	move.w	#184,d0
	move.w	#8,d1
	move.w	#CRY_LIME,d2
	bsr	DrawChar1x

	; Zone / Overdrive / Spacewarp badge
	tst.w	fever_timer
	beq.s	.chk_sw_hud
	lea	str_overdrive,a0
	move.w	#208,d0
	move.w	#8,d1
	move.w	#CRY_YELLOW,d2
	bsr	DrawStr1x
	bra.s	.row2
.chk_sw_hud:
	tst.w	spacewarp_timer
	bne.s	.show_sw
	tst.w	preview_3d
	beq.s	.show_zone
.show_sw:
	lea	str_spacewarp,a0
	move.w	#208,d0
	move.w	#8,d1
	move.w	#CRY_CYAN,d2
	bsr	DrawStr1x
	bra.s	.row2
.show_zone:
	bsr	GetZoneStr
	move.w	#208,d0
	move.w	#8,d1
	move.w	#CRY_HOTPINK,d2
	bsr	DrawStr1x

.row2:
	; Second compact status row (Y=20): Mode + Controls reminder + Mute badge
	cmp.w	#MODE_WRAP,game_mode
	beq.s	.r2_wrap
	lea	str_tag_wall,a0
	move.w	#CRY_ORANGE,d2
	bra.s	.r2_m
.r2_wrap:
	lea	str_tag_wrap,a0
	move.w	#CRY_LIME,d2
.r2_m:
	move.w	#16,d0
	move.w	#20,d1
	bsr	DrawStr1x

	lea	str_mini_keys,a0
	move.w	#72,d0
	move.w	#20,d1
	move.w	#CRY_SILVER,d2
	bsr	DrawStr1x

	tst.w	mute_state
	beq.s	.done
	lea	str_muted,a0
	move.w	#264,d0
	move.w	#20,d1
	move.w	#CRY_RED,d2
	bsr	DrawStr1x
.done:
	rts

; =============================================================================
; DrawPausedHUD
; =============================================================================
DrawPausedHUD:
	bsr	DrawPlayingHUD
	lea	str_paused,a0
	move.w	#112,d0
	move.w	#104,d1
	move.w	#CRY_YELLOW,d2
	bsr	DrawStr2x

	lea	str_resume,a0
	move.w	#68,d0
	move.w	#132,d1
	move.w	#CRY_WHITE,d2
	bsr	DrawStr1x
	rts

; =============================================================================
; DrawMeltOverHUD — Overlaid crisply over Melt-O-Vision screen liquefaction!
; =============================================================================
DrawMeltOverHUD:
	bsr	DrawPlayingHUD

	lea	str_melt1,a0
	move.w	#96,d0
	move.w	#84,d1
	move.w	#CRY_RED,d2
	bsr	DrawStr2x

	lea	str_melt2,a0
	move.w	#68,d0
	move.w	#114,d1
	move.w	#CRY_YELLOW,d2
	bsr	DrawStr1x

	move.l	score,d3
	move.w	#180,d0
	move.w	#114,d1
	move.w	#CRY_WHITE,d2
	bsr	DrawNum5

	lea	str_reboot,a0
	move.w	#56,d0
	move.w	#144,d1
	move.w	#CRY_CYAN,d2
	bsr	DrawStr1x
	rts

; =============================================================================
; GetZoneStr — Returns zone label string in a0
; =============================================================================
GetZoneStr:
	move.w	fx_zone,d0
	cmp.w	#0,d0
	bne.s	.z1
	lea	str_z0,a0
	rts
.z1:	cmp.w	#1,d0
	bne.s	.z2
	lea	str_z1,a0
	rts
.z2:	cmp.w	#2,d0
	bne.s	.z3
	lea	str_z2,a0
	rts
.z3:	lea	str_z3,a0
	rts

; =============================================================================
; Hud_ClearAll — Clear HUD_FB to $0000 (transparent)
; =============================================================================
Hud_ClearAll:
	lea	HUD_FB,a1
	move.l	#(SCR_BYTES/4)-1,d0
	moveq	#0,d1
.lp:	move.l	d1,(a1)+
	subq.l	#1,d0
	bpl.s	.lp
	rts

; =============================================================================
; DrawStr1x — a0=str, d0.w=x, d1.w=y, d2.w=CRY color
; =============================================================================
DrawStr1x:
	movem.l	d0-d3/a0,-(a7)
.lp:	moveq	#0,d3
	move.b	(a0)+,d3
	beq.s	.done
	bsr	DrawChar1x
	addq.w	#8,d0
	bra.s	.lp
.done:
	movem.l	(a7)+,d0-d3/a0
	rts

; =============================================================================
; DrawStr2x — 2x scaled (16x16) bold title string
; =============================================================================
DrawStr2x:
	movem.l	d0-d3/a0,-(a7)
.lp:	moveq	#0,d3
	move.b	(a0)+,d3
	beq.s	.done
	bsr	DrawChar2x
	add.w	#16,d0
	bra.s	.lp
.done:
	movem.l	(a7)+,d0-d3/a0
	rts

; =============================================================================
; DrawNum5 — Draw 5-digit unsigned decimal d3.l at (d0.w, d1.w), color d2.w
; =============================================================================
DrawNum5:
	movem.l	d0-d5/a0,-(a7)
	lea	num_buf+5,a0
	clr.b	(a0)
	moveq	#4,d4
	move.l	d3,d5
.dig:
	divu	#10,d5
	swap	d5			; remainder
	add.b	#'0',d5
	move.b	d5,-(a0)
	clr.w	d5
	swap	d5			; quotient
	dbra	d4,.dig
	bsr	DrawStr1x
	movem.l	(a7)+,d0-d5/a0
	rts

; =============================================================================
; DrawChar1x — d3.w=ASCII, d0.w=x, d1.w=y, d2.w=CRY color (with dark drop shadow)
; =============================================================================
DrawChar1x:
	movem.l	d0-d7/a1-a3,-(a7)
	sub.w	#32,d3
	bmi.s	.exit
	cmp.w	#63,d3
	bgt.s	.exit
	lsl.w	#3,d3
	lea	Font8x8,a1
	add.w	d3,a1

	; Destination = HUD_FB + y*640 + x*2
	move.w	d1,d4
	mulu	#SCR_STRIDE,d4
	move.w	d0,d5
	add.w	d5,d5
	ext.l	d5
	add.l	d5,d4
	lea	HUD_FB,a2
	add.l	d4,a2

	moveq	#7,d6			; 8 rows
.row:
	move.b	(a1)+,d7
	moveq	#7,d5			; 8 bits (MSB first)
	move.l	a2,a3
.col:
	add.b	d7,d7
	bcc.s	.skip
	move.w	d2,(a3)
	; Opaque dark drop shadow (+1px right, +1px down) if still empty
	tst.w	SCR_STRIDE+2(a3)
	bne.s	.skip
	move.w	#$0014,SCR_STRIDE+2(a3)
.skip:
	addq.l	#2,a3
	dbra	d5,.col
	add.l	#SCR_STRIDE,a2
	dbra	d6,.row
.exit:
	movem.l	(a7)+,d0-d7/a1-a3
	rts

; =============================================================================
; DrawChar2x — 16x16 chunky cyberpunk glyph with drop shadow
; =============================================================================
DrawChar2x:
	movem.l	d0-d7/a1-a3,-(a7)
	sub.w	#32,d3
	bmi.s	.exit
	cmp.w	#63,d3
	bgt.s	.exit
	lsl.w	#3,d3
	lea	Font8x8,a1
	add.w	d3,a1

	move.w	d1,d4
	mulu	#SCR_STRIDE,d4
	move.w	d0,d5
	add.w	d5,d5
	ext.l	d5
	add.l	d5,d4
	lea	HUD_FB,a2
	add.l	d4,a2

	moveq	#7,d6
.row:
	move.b	(a1)+,d7
	moveq	#7,d5
	move.l	a2,a3
.col:
	add.b	d7,d7
	bcc.s	.skip
	; 2x2 bright block
	move.w	d2,(a3)
	move.w	d2,2(a3)
	move.w	d2,SCR_STRIDE(a3)
	move.w	d2,SCR_STRIDE+2(a3)
	; 2px dark shadow
	move.w	#$0014,((SCR_STRIDE*2)+4)(a3)
	move.w	#$0014,((SCR_STRIDE*2)+2)(a3)
.skip:
	addq.l	#4,a3
	dbra	d5,.col
	add.l	#SCR_STRIDE*2,a2
	dbra	d6,.row
.exit:
	movem.l	(a7)+,d0-d7/a1-a3
	rts

; =============================================================================
; Strings (.data)
; =============================================================================
	.data
str_title1:	dc.b	"CYBERVIPER",0
str_title2:	dc.b	"2000",0
str_sub:	dc.b	"ATARI JAGUAR 64-BIT ACID SNAKE",0
str_pad_hdr:	dc.b	"-- NOKIA KEYPAD CONTROLS --",0
str_pad1:	dc.b	"   [2] UP",0
str_pad2:	dc.b	"[4] LEFT  [6] RIGHT",0
str_pad3:	dc.b	"  [8] DOWN",0
str_mode_lbl:	dc.b	"[*] MODE: ",0
str_mode_wall:	dc.b	"CYBER WALL",0
str_mode_wrap:	dc.b	"TOROID WRAP",0
str_fx_hint:	dc.b	"[#] FX ZONE:  ",0
str_sw_hint:	dc.b	"[9] SPACEWARP: ",0
str_on:		dc.b	"ON ",0
str_off:	dc.b	"OFF",0
str_start:	dc.b	"PRESS [0] OR [A] TO JACK IN",0
str_hi_lbl:	dc.b	"HI-SCORE: ",0

str_sc_lbl:	dc.b	"SC:",0
str_hi_s:	dc.b	"HI:",0
str_x:		dc.b	"X",0
str_overdrive:	dc.b	"*OVERDRIVE*",0
str_spacewarp:	dc.b	"*SPACEWARP*",0
str_tag_wall:	dc.b	"[WALL]",0
str_tag_wrap:	dc.b	"[WRAP]",0
str_mini_keys:	dc.b	"2468:MV 5:P #:FX 9:WARP",0
str_muted:	dc.b	"MUTE",0

str_z0:		dc.b	"NEON ECHO  ",0
str_z1:		dc.b	"ACID PLASMA",0
str_z2:		dc.b	"CYBER SHEAR",0
str_z3:		dc.b	"HYPER WARP ",0

str_paused:	dc.b	"PAUSED",0
str_resume:	dc.b	"[5]/PAUSE: RESUME  [0]: RESTART",0

str_melt1:	dc.b	"MELTDOWN",0
str_melt2:	dc.b	"FINAL SCORE: ",0
str_reboot:	dc.b	"[0]/A: REBOOT   [*]: TITLE",0

	.bss
	.even
hud_dirty::	ds.w	1
num_buf:	ds.b	8

	.end
