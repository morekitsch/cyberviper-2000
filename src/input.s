; =============================================================================
; input.s — Atari Jaguar Port 1 Keypad + D-Pad Scanner & 2-Deep Turn Queue
; =============================================================================

	.include "jaguar.inc"
	.include "shared.inc"

	.text

; =============================================================================
; Input_Init — Reset input state and turn queue
; =============================================================================
Input_Init::
	clr.l	joy_held
	clr.l	joy_prev
	clr.l	joy_pressed
	clr.w	tq_count
	rts

; =============================================================================
; Input_Poll — Scan all 4 rows of Jaguar Controller Port 1
; Preserves bit 8 ($0100) in JOYSTICK on every write to keep audio unmuted!
; =============================================================================
Input_Poll::
	movem.l	d0-d3,-(a7)
	moveq	#0,d0			; Accumulator for 32-bit joy_held

	; --- Row 0 ($81FE): Pause(B0), A(B1), Up(J8), Down(J9), Left(J10), Right(J11) ---
	move.w	#$81FE,JOYSTICK
	nop
	nop
	move.w	JOYSTICK,d1
	move.w	JOYBUTS,d2
	not.w	d1
	not.w	d2
	btst	#0,d2
	beq.s	.r0_a
	bset	#JOY_PAUSE,d0
.r0_a:	btst	#1,d2
	beq.s	.r0_u
	bset	#JOY_A,d0
.r0_u:	btst	#8,d1
	beq.s	.r0_d
	bset	#JOY_UP,d0
.r0_d:	btst	#9,d1
	beq.s	.r0_l
	bset	#JOY_DOWN,d0
.r0_l:	btst	#10,d1
	beq.s	.r0_r
	bset	#JOY_LEFT,d0
.r0_r:	btst	#11,d1
	beq.s	.row1
	bset	#JOY_RIGHT,d0

	; --- Row 1 ($81FD): B(B1), *(J8), 7(J9), 4(J10), 1(J11) ---
.row1:
	move.w	#$81FD,JOYSTICK
	nop
	nop
	move.w	JOYSTICK,d1
	move.w	JOYBUTS,d2
	not.w	d1
	not.w	d2
	btst	#1,d2
	beq.s	.r1_st
	bset	#JOY_B,d0
.r1_st:	btst	#8,d1
	beq.s	.r1_7
	bset	#JOY_STAR,d0
.r1_7:	btst	#9,d1
	beq.s	.r1_4
	bset	#JOY_7,d0
.r1_4:	btst	#10,d1
	beq.s	.r1_1
	bset	#JOY_4,d0
.r1_1:	btst	#11,d1
	beq.s	.row2
	bset	#JOY_1,d0

	; --- Row 2 ($81FB): C(B1), 0(J8), 8(J9), 5(J10), 2(J11) ---
.row2:
	move.w	#$81FB,JOYSTICK
	nop
	nop
	move.w	JOYSTICK,d1
	move.w	JOYBUTS,d2
	not.w	d1
	not.w	d2
	btst	#1,d2
	beq.s	.r2_0
	bset	#JOY_C,d0
.r2_0:	btst	#8,d1
	beq.s	.r2_8
	bset	#JOY_0,d0
.r2_8:	btst	#9,d1
	beq.s	.r2_5
	bset	#JOY_8,d0
.r2_5:	btst	#10,d1
	beq.s	.r2_2
	bset	#JOY_5,d0
.r2_2:	btst	#11,d1
	beq.s	.row3
	bset	#JOY_2,d0

	; --- Row 3 ($81F7): Option(B1), #(J8), 9(J9), 6(J10), 3(J11) ---
.row3:
	move.w	#$81F7,JOYSTICK
	nop
	nop
	move.w	JOYSTICK,d1
	move.w	JOYBUTS,d2
	not.w	d1
	not.w	d2
	btst	#1,d2
	beq.s	.r3_h
	bset	#JOY_OPTION,d0
.r3_h:	btst	#8,d1
	beq.s	.r3_9
	bset	#JOY_HASH,d0
.r3_9:	btst	#9,d1
	beq.s	.r3_6
	bset	#JOY_9,d0
.r3_6:	btst	#10,d1
	beq.s	.r3_3
	bset	#JOY_6,d0
.r3_3:	btst	#11,d1
	beq.s	.finish
	bset	#JOY_3,d0

.finish:
	move.w	#$81FE,JOYSTICK		; Park with audio unmuted

	move.l	joy_held,d1		; Previous frame state
	move.l	d0,joy_held
	move.l	d1,joy_prev
	not.l	d1
	and.l	d0,d1			; Rising edge = newly pressed
	move.l	d1,joy_pressed

	movem.l	(a7)+,d0-d3
	rts

; =============================================================================
; Input_ClearQueue — Empty the 2-deep directional turn queue
; =============================================================================
Input_ClearQueue::
	clr.w	tq_count
	rts

; =============================================================================
; Input_PushDir — Enqueue direction d0.w (0..3) if valid vs last direction d1.w
; Prevents 180-degree reversal and duplicate consecutive turns.
; =============================================================================
Input_PushDir::
	movem.l	d2-d3,-(a7)
	move.w	tq_count,d2
	cmp.w	#2,d2
	bge.s	.done			; Queue full

	; Determine reference direction (last queued dir, or current snake dir in d1.w)
	tst.w	d2
	beq.s	.use_curr
	move.w	tq_slot0,d1		; Compare against queued turn 0
.use_curr:
	cmp.w	d0,d1
	beq.s	.done			; Same direction -> ignore

	; Reject 180-degree opposite: (d0 ^ d1) == 2 (since UP=0,RT=1,DN=2,LT=3)
	move.w	d0,d3
	eor.w	d1,d3
	cmp.w	#2,d3
	beq.s	.done

	; Store into queue
	tst.w	d2
	bne.s	.slot1
	move.w	d0,tq_slot0
	move.w	#1,tq_count
	bra.s	.done
.slot1:
	move.w	d0,tq_slot1
	move.w	#2,tq_count
.done:
	movem.l	(a7)+,d2-d3
	rts

; =============================================================================
; Input_PopDir — Pop next queued direction into d0.w; returns d1.w=1 if popped
; =============================================================================
Input_PopDir::
	moveq	#0,d1
	tst.w	tq_count
	beq.s	.empty
	move.w	tq_slot0,d0
	move.w	tq_slot1,tq_slot0
	subq.w	#1,tq_count
	moveq	#1,d1
.empty:
	rts

; =============================================================================
; BSS
; =============================================================================
	.bss
	.even
joy_held::	ds.l	1
joy_prev::	ds.l	1
joy_pressed::	ds.l	1
tq_count:	ds.w	1
tq_slot0:	ds.w	1
tq_slot1:	ds.w	1

	.end
