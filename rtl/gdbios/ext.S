| GameDrive BIOS extension, in the ROM at $F16040: GPU reads. The blob reaches it through the
| jump table below; blob routines are called at their offsets from the blob's start, which
| FRead finds from a6 (h_fread, as dispatch leaves it).

#include "gd.inc"
#include "blobsyms.inc"

	.equ    WAIT_LOOPS, 0x40000     | about a second with no sector arriving

	.section .text.start,"ax"
	.globl  _ext
_ext:
	bra.w   initgpu                 | +0  GD_InitGPURead
	bra.w   apos                    | +4  GD_FAsyncPos
	bra.w   wait                    | +8  GD_FAsyncWait
	bra.w   aactive                 | +12 GD_FAsyncActive
	bra.w   fread                   | +16 FRead with GPU flags, from h_fread
	bra.w   wait                    | +20 before every dispatched call

	.text

| InitGPURead: a0 = 224 bytes of GPU RAM, long aligned; d0 = flags (one handler serves both).
| Copies the handler there and points the DSP-interrupt vector at it. Clobbers d0/d1/a0/a1.
initgpu:
	move.l  %a0,%d1
	lea     gpu_handler,%a1
1:      move.l  (%a1)+,(%a0)+
	cmpa.l  #gpu_handler_end,%a1
	jbcs    1b
	| Vector 1 as longs: movei #handler,r28 (low word first), jump (r28), nop, nop.
	lea     gpu_vector,%a1
	movea.l #0xF03010,%a0
	move.w  (%a1),%d0
	swap    %d0
	move.w  %d1,%d0
	move.l  %d0,(%a0)+
	move.l  %d1,%d0
	move.w  6(%a1),%d0
	move.l  %d0,(%a0)+
	move.l  8(%a1),(%a0)
	moveq   #1,%d0
	move.l  %d0,G+GS_HANDLER
	moveq   #0,%d0
	rts

| FAsyncPos: where the next sector goes.
apos:
	move.l  G+GS_DST,%d0
	rts

| FAsyncActive: 1 while a read runs.
aactive:
	moveq   #0,%d0
	tst.l   G+GS_ACTIVE
	sne     %d0
	neg.b   %d0
	rts

| Waits for a running read; 0, or -1 after giving up when no sector came for a while (the GPU
| not taking the interrupt). Clobbers d0/d1.
wait:
	move.l  G+GS_LEFT,%d1
	move.l  #WAIT_LOOPS,%d0
1:      tst.l   G+GS_ACTIVE
	jbeq    9f
	cmp.l   G+GS_LEFT,%d1
	jbeq    2f
	move.l  G+GS_LEFT,%d1
	move.l  #WAIT_LOOPS,%d0
2:      subq.l  #1,%d0
	jbne    1b
	clr.w   GDH_IRQ                 | (nothing pending: a late interrupt does nothing)
	clr.l   G+GS_ACTIVE
	moveq   #-1,%d0
	rts
9:      moveq   #0,%d0
	rts

| FRead with GPU flags: d0 = flags << 16 | handle, a0 = buffer, d1 = size; a4/a5 set,
| a6 = h_fread. Streams whole sectors of a contiguous stretch through the GPU handler; a part
| sector at the start and anything past a cluster break go through the plain CPU read.
| Registers: a2 blob, a3 file, a6 destination, d4 flags, d5 handle, d6 bytes left, d7 LBA.
fread:
	tst.l   GS_HANDLER(%a5)
	jbeq    .fail                   | GD_InitGPURead not called
	movea.l %a6,%a2
	suba.w  #OFF_h_fread,%a2
	move.l  %d0,%d4
	swap    %d4
	cmp.w   #2,%d4
	jbhi    .fail
	move.w  %d0,%d5
	move.l  %d1,%d6
	movea.l %a0,%a6
	jsr     OFF_fh(%a2)
	jbeq    .denied
	btst    #6,F_FL(%a3)            | FL_VIRT
	jbne    .cpurest
	btst    #0,F_FL(%a3)            | FA_READ
	jbeq    .denied
	move.l  F_FSIZE(%a3),%d0
	sub.l   F_FPTR(%a3),%d0
	cmp.l   %d0,%d6
	jbls    1f
	move.l  %d0,%d6
1:      tst.l   %d6
	jbeq    .ok
	move.l  F_FPTR(%a3),%d1         | a part sector first
	and.l   #511,%d1
	jbeq    2f
	neg.l   %d1
	add.l   #512,%d1
	cmp.l   %d6,%d1
	jbls    3f
	move.l  %d6,%d1
3:      jbsr    .cpuread
	jbne    .ret
	tst.l   %d6
	jbeq    .ok
2:      move.l  %d1,%d0                 | slack to the request's 32-byte multiple: -(head + rest) & 31
	add.l   %d6,%d0
	neg.l   %d0
	moveq   #31,%d2
	and.l   %d2,%d0
	move.l  %d0,GS_LAST(%a5)
	move.w  %a6,%d0                 | GPU stores need a long-aligned destination
	and.w   #3,%d0
	jbne    .cpurest
	move.l  F_FPTR(%a3),%d0         | the cluster holding the pointer
	and.l   V_BMASK(%a5),%d0
	jbne    4f
	move.l  F_SCLUST(%a3),%d0
	tst.l   F_CLUST(%a3)
	jbeq    5f
	move.l  F_CLUST(%a3),%d0
	jsr     OFF_fat_get(%a2)
	jbra    5f
4:      move.l  F_CLUST(%a3),%d0
5:      move.l  %d0,%d7
	moveq   #9,%d1                  | clusters spanned after it
	add.b   V_CSH(%a5),%d1
	move.l  F_FPTR(%a3),%d2
	move.l  %d2,%d3
	add.l   %d6,%d3
	subq.l  #1,%d3
	lsr.l   %d1,%d2
	lsr.l   %d1,%d3
	sub.l   %d2,%d3
	move.l  %d7,%d0
	jbra    7f
6:      move.l  %d0,%d2                 | each must follow the last
	jsr     OFF_fat_get(%a2)
	addq.l  #1,%d2
	cmp.l   %d2,%d0
	jbne    .cpurest
7:      subq.l  #1,%d3
	jbcc    6b
	move.l  %d7,%d0                 | LBA: data area + cluster's first sector + sector in it
	subq.l  #2,%d0
	move.b  V_CSH(%a5),%d1
	lsl.l   %d1,%d0
	add.l   V_DATABASE(%a5),%d0
	move.l  F_FPTR(%a3),%d1
	moveq   #9,%d2
	lsr.l   %d2,%d1
	moveq   #0,%d2
	move.b  V_CMASK(%a5),%d2
	and.l   %d2,%d1
	add.l   %d1,%d0
	move.l  %d0,%d7
	move.l  %d6,%d2                 | sectors
	add.l   #511,%d2
	moveq   #9,%d3
	lsr.l   %d3,%d2
	move.l  %d6,%d1                 | the last one's bytes, plus the slack, in longs, up to 512
	and.l   #511,%d1
	jbne    8f
	move.l  #512,%d1
8:      move.l  GS_LAST(%a5),%d3
	add.l   %d1,%d3
	cmp.l   #512,%d3
	jbls    9f
	move.l  #512,%d3
9:      moveq   #-4,%d0
	and.l   %d0,%d3
	cmp.l   %d1,%d3
	jbcs    .cpurest                | (no room for a whole long past the end)
	move.l  F_FPTR(%a3),%d0         | the file at the end already; caches out of the buffers
	add.l   %d6,%d0
	movem.l %d2-%d3/%d7,-(%sp)
	jsr     OFF_seek(%a2)
	jbne    .pop
	jsr     OFF_flush_all(%a2)
	tst.l   %d0
.pop:   movem.l (%sp)+,%d2-%d3/%d7
	jbne    .ret
	moveq   #-1,%d0
	move.l  %d0,C0+C_TAG(%a5)
	move.l  %d0,C1+C_TAG(%a5)
	move.l  %d2,GS_LEFT(%a5)
	move.l  %a6,GS_DST(%a5)
	move.l  %d3,GS_LAST(%a5)
	clr.l   GS_BUF(%a5)
	moveq   #1,%d0
	move.l  %d0,GS_ACTIVE(%a5)
	move.w  #GDH_IRQ_EN,IRQ(%a4)
	move.l  %d7,%d0
	swap    %d0
	move.w  %d0,SD_LBA_HI(%a4)
	move.w  %d7,SD_LBA_LO(%a4)
	move.w  #GDH_SD_READ,SD_CMD(%a4)
	cmp.w   #1,%d4
	jbeq    wait                    | GD_FREAD_GPU: done before returning
.ok:    moveq   #0,%d0
.ret:   rts
.fail:  moveq   #-1,%d0
	rts
.denied:
	moveq   #-FR_DENIED,%d0
	rts

| The rest, d6 bytes, as a plain FRead.
.cpurest:
	move.l  %d6,%d1
	jbsr    .cpuread
	rts

| d1 bytes into a6 through h_fread with no flags; a6 and d6 move on. Z set on success, else
| the error in d0.
.cpuread:
	movem.l %d1/%d4-%d7/%a2-%a3/%a6,-(%sp)
	moveq   #0,%d0
	move.w  %d5,%d0
	movea.l %a6,%a0
	jsr     OFF_h_fread(%a2)
	movem.l (%sp)+,%d1/%d4-%d7/%a2-%a3/%a6
	tst.w   %d0
	jbne    9f
	adda.l  %d1,%a6
	sub.l   %d1,%d6
	moveq   #0,%d0
9:      rts
