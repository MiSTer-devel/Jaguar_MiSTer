| Header, call table and dispatch.
|
| Callers do "jsr 4*n(a6)" with a6 at the blob base. Entries that need state
| are "bsr.w dispatch": the return address it pushes tells dispatch which
| handler to run. Handlers get the caller d0/d1/a0/a1 unchanged, may clobber
| anything, and return in d0; dispatch keeps d2-d7/a2-a6 for the caller.

#include "gd.inc"

	.section .text.start,"ax"
	.globl  _start
_start:
	.word   0x0100                  | BIOS version, BCD
	.word   26                      | highest entry
	bra.w   init                    | 1  Init
	bra.w   fail                    | 2  InitGPURead
	bra.w   version                 | 3  BIOSVersion
	bra.w   done                    | 4  ROMWriteEnable
	bra.w   fail                    | 5  ROMSetPage
	bra.w   fail                    | 6  ROMSetPages
	bsr.w   dispatch                | 7  GetCartSerial
	bsr.w   dispatch                | 8  GetCardSerial
	bsr.w   dispatch                | 9  CardIn
	bsr.w   dispatch                | 10 FOpen
	bsr.w   dispatch                | 11 FClose
	bsr.w   dispatch                | 12 FSeek
	bsr.w   dispatch                | 13 FRead
	bsr.w   dispatch                | 14 FWrite
	bsr.w   dispatch                | 15 FTell
	bsr.w   dispatch                | 16 FSize
	bra.w   fail                    | 17 FAsyncPos
	bra.w   done                    | 18 FAsyncWait
	bra.w   ok                      | 19 FAsyncActive
	bsr.w   dispatch                | 20 FInfo
	bsr.w   dispatch                | 21 DOpen
	bsr.w   dispatch                | 22 DRead
	bsr.w   dispatch                | 23 DClose
	bsr.w   dispatch                | 24 Reset
	bsr.w   dispatch                | 25 SetLED
	bsr.w   dispatch                | 26 DebugString
table_end:

| Handler offsets, one per table entry from 7 on.
handlers:
	.word   h_cartsn - handlers, h_cardsn - handlers, h_cardin - handlers
	.word   h_fopen - handlers, h_fclose - handlers, h_fseek - handlers
	.word   h_fread - handlers, h_fwrite - handlers, h_ftell - handlers
	.word   h_fsize - handlers, 0, 0, 0
	.word   h_finfo - handlers, h_dopen - handlers, h_dread - handlers
	.word   h_dclose - handlers, h_reset - handlers, h_setled - handlers
	.word   h_debug - handlers

	.globl  fail, ok
fail:   moveq   #-1,%d0
done:   rts
ok:     moveq   #0,%d0
	rts
version:
	move.w  _start(%pc),%d0
	rts

| Init: the install buffer past the downloaded bytes is our state, so clear
| it, then dispatch to "ok" so the first enter mounts the image.
init:
	lea     G(%pc),%a0
	move.w  #G_SIZE / 2 - 1,%d0
1:      clr.w   (%a0)+
	dbra    %d0,1b
	move.l  %a6,-(%sp)
	movem.l %d2-%d7/%a2-%a6,-(%sp)
	lea     ok(%pc),%a6
	jbra    2f

| Stack on entry: table return address, caller return address.
dispatch:
	movem.l %d2-%d7/%a2-%a6,-(%sp)
	move.l  44(%sp),%d2
	lea     _start+4*7+4(%pc),%a6
	sub.l   %a6,%d2                 | 4 * (n - 7)
	lsr.w   #1,%d2
	lea     handlers(%pc),%a6
	adda.w  0(%a6,%d2.w),%a6
2:      movem.l %d0-%d1/%a0-%a1,-(%sp)
	lea     G(%pc),%a5
	movea.l #HW_BASE,%a4
	bsr.w   enter
	movem.l (%sp)+,%d0-%d1/%a0-%a1
	jsr     (%a6)
	movem.l (%sp)+,%d2-%d7/%a2-%a6
	addq.l  #4,%sp
	rts
