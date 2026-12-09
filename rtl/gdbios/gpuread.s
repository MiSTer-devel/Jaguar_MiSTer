; GameDrive GPU read handler (rmac). GD_InitGPURead copies gpu_handler to the game's 224 bytes of
; GPU RAM and points the DSP-interrupt vector at it with gpu_vector. Each cart interrupt means one
; sector has arrived: the next one is started into the other buffer and this one copied out.
; Jerry and the GPU latch are acknowledged on entry and the latch is left alone on exit, so a
; sector finishing during the copy interrupts again as soon as we return.
; Runs at any address: relative branches and MOVE PC only. Saves the r24-r27 it uses (4 longs on
; the stack) and the flags.

GS		.equ	$F16E00		; read state in BIOS RAM (gd.inc: G + GS)
GS_LEFT		.equ	GS		; sectors still to copy, the one just finished included
GS_DST		.equ	GS+4		; where it goes
GS_LAST		.equ	GS+8		; bytes copied from the last sector (a multiple of 4)
GS_BUF		.equ	GS+12		; buffer it is in: 0 or $200
GS_ACTIVE	.equ	GS+16

GD_IRQ		.equ	$F16034		; write 1: pending cleared, still enabled; 0: off
GD_SD_CMD	.equ	$F1601C
GD_BUF0		.equ	$F16800
J_INT		.equ	$F10020
G_FLAGS		.equ	$F02100

		.globl	gpu_handler
		.globl	gpu_handler_end
		.globl	gpu_vector

		.text
		.long
gpu_handler:
		.gpu
		.org	$F03000
		movei	#G_FLAGS,r30
		load	(r30),r29		; the interrupted program's flags, before anything changes them
		subq	#4,r31
		store	r24,(r31)
		subq	#4,r31
		store	r25,(r31)
		subq	#4,r31
		store	r26,(r31)
		subq	#4,r31
		store	r27,(r31)
		movei	#J_INT,r26
		moveq	#1,r27
		bset	#8,r27
		storew	r27,(r26)		; Jerry's external interrupt seen, still enabled
		move	r29,r28
		bset	#10,r28
		store	r28,(r30)		; the GPU's DSP-interrupt latch cleared
		movei	#GD_IRQ,r26
		loadw	(r26),r27
		btst	#1,r27			; a sector really finished? (not a stale interrupt
		jr	ne,.go			; from a read FAsyncWait gave up on)
		moveq	#1,r27
.far:		move	pc,r28
		movei	#.out-.far,r30
		add	r30,r28
		jump	(r28)
		nop
.go:		storew	r27,(r26)		; cart acknowledged, still enabled
		movei	#GS,r24
		load	(r24),r25		; sectors left
		move	r24,r26
		addq	#12,r26			; GS_BUF
		load	(r26),r27		; this sector's buffer, 0 or $200
		movei	#$200,r30
		xor	r27,r30
		store	r30,(r26)		; the other one, for the next sector
		cmpq	#1,r25
		jr	eq,.copy		; the last: nothing to start
		move	r30,r28
		shrq	#1,r28			; $100 selects buffer 1
		bset	#2,r28			; read the next sector
		movei	#GD_SD_CMD,r30
		storew	r28,(r30)
.copy:
		movei	#GD_BUF0,r28
		add	r27,r28			; from
		move	r24,r26
		addq	#4,r26			; GS_DST
		load	(r26),r27		; to
		moveq	#1,r30
		shlq	#7,r30			; 128 longs in a sector
		cmpq	#1,r25
		jr	ne,.loop
		nop				; (not shlq: the move below can land before its result)
		move	r24,r30
		addq	#8,r30
		load	(r30),r30		; GS_LAST bytes of the last one
		shrq	#2,r30
.loop:
		load	(r28),r24
		addq	#4,r28
		store	r24,(r27)
		subq	#1,r30
		jr	ne,.loop
		addq	#4,r27
		store	r27,(r26)
		move	r26,r24
		subq	#4,r24			; GS
		subq	#1,r25
		jr	ne,.out
		store	r25,(r24)
		movei	#GD_IRQ,r26		; all copied: cart interrupt off, then idle
		storew	r25,(r26)
		addq	#16,r24			; GS_ACTIVE
		store	r25,(r24)
.out:
		load	(r31),r27
		addq	#4,r31
		load	(r31),r26
		addq	#4,r31
		load	(r31),r25
		addq	#4,r31
		load	(r31),r24
		addq	#4,r31
		movei	#G_FLAGS,r30
		bclr	#3,r29			; IMASK off
		load	(r31),r28
		addq	#2,r28
		addq	#4,r31
		jump	(r28)
		store	r29,(r30)		; flags as they were, IMASK off
		.68000
gpu_handler_end:

; Vector 1 (the DSP interrupt), its immediate patched with the handler's address.
		.long
gpu_vector:
		.gpu
		.org	$F03010
		movei	#0,r28
		jump	(r28)
		nop
		nop
		.68000
