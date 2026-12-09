| GameDrive BIOS calls and the NETIN line queue. Handlers run with a4/a5
| set up by dispatch and get the caller registers listed for each call.

#include "gd.inc"

	.text
	.globl  enter
	.globl  h_cartsn, h_cardsn, h_cardin, h_fopen, h_fclose, h_fseek
	.globl  h_fread, h_fwrite, h_ftell, h_fsize, h_finfo, h_dopen
	.globl  h_dread, h_dclose, h_reset, h_setled, h_debug

netin_sfn:
	.ascii  "NETIN   TXT"
	.even

| --- NETIN line queue --------------------------------------------------------
| Received lines go to the slot after N_CUR; the virtual file serves N_CUR.

| a0 = scratch slot d0.b. Clobbers d0.
slot:   and.w   #1,%d0
	ror.w   #7,%d0                  | 512 bytes per slot
	lea     SCRATCH(%a4),%a0
	adda.w  %d0,%a0
	rts

| current <- next if a complete next line is waiting.
advance:
	tst.b   N_NDONE(%a5)
	jbeq    9f
	bchg    #0,N_CUR(%a5)
	move.w  N_NLEN(%a5),N_CLEN(%a5)
	clr.w   N_NLEN(%a5)
	clr.b   N_NDONE(%a5)
9:      rts

| Adds received byte d0 to the line being assembled. Clobbers d0/d1/a0.
rx_byte:
	cmp.b   #'\r',%d0
	jbeq    9f
	move.b  %d0,%d1
	move.b  N_CUR(%a5),%d0
	addq.b  #1,%d0
	jbsr    slot
	move.w  N_NLEN(%a5),%d0
	cmp.b   #'\n',%d1
	jbne    2f
	| A line ends unless it is being dropped, is empty, or already ended.
	tst.w   N_NDONE(%a5)               | also N_DROP
	jbne    1f
	tst.w   %d0
	jbeq    1f
	move.b  %d1,0(%a0,%d0.w)
	st      N_NDONE(%a5)
	tst.b   N_ALIVE(%a5)
	jbne    1f
	st      N_ALIVE(%a5)            | first line: serve it at once
	jbsr    advance
1:      clr.b   N_DROP(%a5)
9:      rts
2:      tst.b   N_DROP(%a5)
	jbne    9b
	| A new line replaces a waiting one; the newest line wins.
	tst.b   N_NDONE(%a5)
	jbeq    3f
	clr.b   N_NDONE(%a5)
	moveq   #0,%d0
3:      cmp.w   #511,%d0
	jbcs    4f
	st      N_DROP(%a5)
	moveq   #0,%d0
	jbra    5f
4:      move.b  %d1,0(%a0,%d0.w)
	addq.w  #1,%d0
5:      move.w  %d0,N_NLEN(%a5)
	rts

| Runs before every call: drains the UART and remounts after a media
| change, closing every handle. May clobber anything but a4-a6.
enter:
	jsr     EXT_WAIT                | (a GPU read running finishes first)
	moveq   #GDH_UART_RX_OVER,%d0
	and.w   UART_STAT(%a4),%d0
	jbeq    1f
	st      N_DROP(%a5)
1:      move.w  #2047,%d3
2:      move.w  UART_DATA(%a4),%d0
	jbpl    3f                      | no byte
	jbsr    rx_byte
	dbra    %d3,2b
3:      tst.b   V_INITED(%a5)
	jbeq    4f
	moveq   #GDH_SD_CHANGED,%d0
	and.w   SD_STAT(%a4),%d0
	jbeq    9f
4:      st      V_INITED(%a5)
	move.w  #GDH_SD_CLR_CHANGED,SD_CMD(%a4)
	lea     FILES(%a5),%a0
	moveq   #(L_FSI + 2 - FILES) / 2 - 1,%d0
5:      clr.w   (%a0)+
	dbra    %d0,5b
	moveq   #-1,%d0
	move.l  %d0,C0+C_TAG(%a5)
	move.l  %d0,C1+C_TAG(%a5)
	move.w  #GDH_SD_BUF1,C1+C_SEL(%a5)
	bra.w   mount
9:      rts

| Z clear if path a0 names /NETIN.TXT while the link is up.
| Clobbers d0/d1/d7/a0/a1/a3/a6.
is_netin:
	tst.b   N_ALIVE(%a5)
	jbeq    9f
	movea.l %a0,%a3
	bsr.w   skip_sep
	movea.l %a3,%a0
	lea     L_SFN(%a5),%a1
	bsr.w   make_sfn
	tst.b   (%a0)
	jbne    8f
	tst.b   11(%a1)
	jbeq    9f
	lea     netin_sfn(%pc),%a0
	moveq   #10,%d1
1:      cmpm.b  (%a0)+,(%a1)+
	dbne    %d1,1b
	jbne    8f
	moveq   #1,%d0
	rts
8:      moveq   #0,%d0
9:      rts

| --- Info records ------------------------------------------------------------

| Writes "NAME.EXT" for entry a0 to a1. d1 bits 3/4 lower-case the name and
| extension, as in the entry byte 12 flags. Clobbers d0/d1/d7/a1.
sfn_str:
	moveq   #0,%d7
1:      move.b  0(%a0,%d7.w),%d0
	cmp.b   #' ',%d0
	jbeq    4f
	cmp.b   #8,%d7
	jbne    2f
	move.b  #'.',(%a1)+
	lsr.b   #1,%d1                  | extension flag into bit 3
2:      btst    #3,%d1
	jbeq    3f
	cmp.b   #'A',%d0
	jbcs    3f
	cmp.b   #'Z',%d0
	jbhi    3f
	add.b   #32,%d0
3:      move.b  %d0,(%a1)+
4:      addq.w  #1,%d7
	cmp.w   #11,%d7
	jbne    1b
	clr.b   (%a1)
	rts

| Fills the CGDFileInfoShort/Long record at L_REC from entry a0: size,
| date, time, attributes, 8.3 name, then the long name if L_LFN is set.
| Without a valid long name, the long name is the short one.
| Clobbers d0/d1/d7/a1/a6.
fill:
	movea.l L_REC(%a5),%a6
	moveq   #28,%d1
	bsr.w   ld32
	moveq   #3,%d1
1:      move.b  %d0,0(%a6,%d1.w)
	lsr.l   #8,%d0
	dbra    %d1,1b
	move.b  25(%a0),4(%a6)
	move.b  24(%a0),5(%a6)
	move.b  23(%a0),6(%a6)
	move.b  22(%a0),7(%a6)
	move.b  11(%a0),8(%a6)
	lea     9(%a6),%a1
	moveq   #0,%d1
	jbsr    sfn_str
	move.l  L_LFN(%a5),%d0
	jbeq    9f
	tst.b   L_LFNOK(%a5)
	jbne    9f
	movea.l %d0,%a1
	move.b  12(%a0),%d1
	jbra    sfn_str
9:      rts

| --- Calls -------------------------------------------------------------------

| GetCartSerial: a0 = 16-byte buffer (any alignment), from the window's eight serial words.
h_cartsn:
	moveq   #0,%d1
1:      move.w  %d1,SERIAL_IDX(%a4)
	move.w  SERIAL_DATA(%a4),%d0
	ror.w   #8,%d0
	move.b  %d0,(%a0)+
	ror.w   #8,%d0
	move.b  %d0,(%a0)+
	addq.w  #1,%d1
	cmp.w   #8,%d1
	jbne    1b
	bra.w   ok

| GetCardSerial: a0 = 16-byte buffer, filled from the FAT volume ID.
h_cardsn:
	moveq   #-1,%d0
	tst.b   V_MOUNTED(%a5)
	jbeq    9f
	move.l  V_VOLID(%a5),%d0
	moveq   #3,%d1
1:      rol.l   #8,%d0
	move.b  %d0,(%a0)+
	dbra    %d1,1b
	moveq   #11,%d1
2:      clr.b   (%a0)+
	dbra    %d1,2b
	moveq   #0,%d0
9:      rts

| CardIn: 1 with an image mounted or the NETIN link up.
h_cardin:
	moveq   #GDH_SD_MOUNTED,%d0
	and.w   SD_STAT(%a4),%d0
	or.b    N_ALIVE(%a5),%d0
	sne     %d0
	neg.b   %d0
	rts

| a3 = open file (fh) or a2 = open directory (dh) for handle d0.w, with Z
| clear; Z set if the handle is not open. Clobbers d7.
fh:     cmp.w   #NFILE,%d0
	jbcc    9f
	moveq   #F_SIZE,%d7
	mulu.w  %d0,%d7
	lea     FILES(%a5,%d7.w),%a3
	tst.b   (%a3)
	rts
dh:     cmp.w   #NDIR,%d0
	jbcc    9f
	moveq   #D_SIZE,%d7
	mulu.w  %d0,%d7
	lea     DIRS(%a5,%d7.w),%a2
	tst.b   (%a2)
	rts
9:      moveq   #0,%d7
	rts

| Sets L_REC to record a1 and L_LFN to its long name if d0 bit 0 is set.
rec:    move.l  %a1,L_REC(%a5)
	clr.l   L_LFN(%a5)
	btst    #0,%d0
	jbeq    9f
	lea     22(%a1),%a1
	move.l  %a1,L_LFN(%a5)
9:      rts

too_many:
	moveq   #-FR_TOO_MANY_OPEN_FILES,%d0
	rts
denied: moveq   #-FR_DENIED,%d0
	rts
not_ready:
	moveq   #-FR_NOT_READY,%d0
	rts
bad_object:
	moveq   #-FR_INVALID_OBJECT,%d0
	rts

| FOpen: a0 = name, d0.w = mode. Returns a handle or < 0.
h_fopen:
	moveq   #0x3F,%d1
	and.w   %d0,%d1
	move.w  %d1,L_MODE(%a5)
	movea.l %a0,%a2
	moveq   #-1,%d6
1:      addq.w  #1,%d6
	move.w  %d6,%d0
	jbsr    fh
	jbne    1b
	cmp.w   #NFILE,%d6
	jbcc    too_many
	move.l  %a3,L_FP(%a5)
	move.w  %d6,L_H(%a5)
	movea.l %a2,%a0
	jbsr    is_netin
	jbeq    3f
	| The virtual file is read-only and holds the current line plus "\n".
	moveq   #FA_WRITE + FA_CREATE_NEW + FA_CREATE_ALWAYS,%d0
	and.w   L_MODE(%a5),%d0
	jbne    denied
	movea.l L_FP(%a5),%a3
	moveq   #0,%d0
	move.w  N_CLEN(%a5),%d0
	addq.l  #1,%d0
	move.l  %d0,F_FSIZE(%a3)
	moveq   #FL_OPEN + FL_VIRT - 256,%d0  | only the low byte is used
	jbra    .Lsetup
3:      tst.b   V_MOUNTED(%a5)
	jbeq    not_ready
	move.w  L_MODE(%a5),%d1
	and.w   #~FA_READ,%d1
	jbeq    4f
	moveq   #-FR_WRITE_PROTECTED,%d0
	moveq   #GDH_SD_READONLY,%d1
	and.w   SD_STAT(%a4),%d1
	jbne    .Lret
	| Once we write to FAT32, its FSInfo free count is no longer known.
	tst.b   V_FAT32(%a5)
	jbeq    4f
	bset    #0,L_FSI(%a5)
	jbne    4f
	move.l  V_FSINFO(%a5),%d1
	bsr.w   sect_d
	jbeq    4f
	moveq   #0,%d1
	bsr.w   ld32
	cmp.l   #0x41615252,%d0         | "RRaA"
	jbne    4f
	moveq   #-1,%d0
	move.w  #488,%d1
	bsr.w   st32
	st      C0+C_DIRTY(%a5)
4:      clr.l   L_LFN(%a5)
	movea.l %a2,%a0
	movea.l L_FP(%a5),%a2           | the free file slot is the cursor
	bsr.w   find
	tst.l   %d0
	jbmi    .Lmissing
	jbne    .Lbadname
	move.l  D_SECT(%a2),L_ESECT(%a5)
	move.b  D_IDX+1(%a2),L_EIDX(%a5)
	move.w  L_MODE(%a5),%d1
	moveq   #FA_CREATE,%d2
	and.w   %d1,%d2
	jbeq    5f
	moveq   #-FR_DENIED,%d0
	moveq   #AM_RDO + AM_DIR,%d2
	and.b   11(%a0),%d2
	jbne    .Lret
	moveq   #-FR_EXIST,%d0
	btst    #2,%d1                  | FA_CREATE_NEW
	jbne    .Lret
	jbra    .Lopened
5:      moveq   #-FR_NO_FILE,%d0
	btst    #4,11(%a0)              | a directory
	jbne    .Lret
	btst    #1,%d1                  | FA_WRITE needs a writable entry
	jbeq    .Lopened
	moveq   #-FR_DENIED,%d0
	btst    #0,11(%a0)
	jbeq    .Lopened
.Lret:
	rts
.Lbadname:
	moveq   #-FR_INVALID_NAME,%d0
	rts
.Lmissing:
	moveq   #-FR_NO_FILE,%d1
	cmp.l   %d1,%d0
	jbne    .Lret
	moveq   #FA_CREATE,%d1
	and.w   L_MODE(%a5),%d1
	jbeq    .Lret
	bsr.w   create
	jbne    .Lret
.Lopened:
	move.l  L_ESECT(%a5),%d1
	move.b  L_EIDX(%a5),%d0
	bsr.w   dent
	jbeq    .Ldisk
	movea.l L_FP(%a5),%a3
	move.l  L_ESECT(%a5),F_DSECT(%a3)
	move.b  L_EIDX(%a5),F_DIDX(%a3)
	bsr.w   ent_clust
	move.l  %d0,F_SCLUST(%a3)
	moveq   #28,%d1
	bsr.w   ld32
	move.l  %d0,F_FSIZE(%a3)
	moveq   #FL_OPEN - 256,%d0
.Lsetup:                                | d0 = flags to add to the mode
	clr.l   F_FPTR(%a3)
	clr.l   F_CLUST(%a3)
	moveq   #FA_READ + FA_WRITE,%d1
	and.w   L_MODE(%a5),%d1
	or.b    %d1,%d0
	move.b  %d0,F_FL(%a3)
	btst    #3,L_MODE+1(%a5)        | FA_CREATE_ALWAYS: truncate
	jbeq    6f
	move.l  F_SCLUST(%a3),%d0
	clr.l   F_SCLUST(%a3)
	clr.l   F_FSIZE(%a3)
	bsr.w   free_chain
	jbne    .Lfail
	bsr.w   sync
	jbra    7f
6:      bsr.w   flush_all
7:      jbne    .Lfail
	btst    #5,L_MODE+1(%a5)        | FA_SEEKEND
	jbeq    .Lhandle
	move.l  F_FSIZE(%a3),%d0
	bsr.w   seek
	jbne    .Lfail
.Lhandle:
	moveq   #0,%d0
	move.w  L_H(%a5),%d0
	rts
.Ldisk:
	moveq   #-FR_DISK_ERR,%d0
	rts
.Lfail:
	clr.b   F_FL(%a3)
	rts

| FClose: d0.w = handle. Closing a read virtual file moves to the next line.
h_fclose:
	jbsr    fh
	jbeq    bad_object
	moveq   #FL_VIRT + FL_TOUCHED,%d0
	and.b   F_FL(%a3),%d0
	cmp.b   #FL_VIRT + FL_TOUCHED,%d0
	jbne    1f
	jbsr    advance
1:      clr.b   F_FL(%a3)
	bra.w   ok

| FSeek: d0 = how << 16 | handle, d1 = offset.
h_fseek:
	jbsr    fh
	jbeq    bad_object
	swap    %d0
	cmp.w   #1,%d0
	jbne    1f
	add.l   F_FPTR(%a3),%d1
1:      cmp.w   #2,%d0
	jbne    2f
	add.l   F_FSIZE(%a3),%d1
2:      move.l  %d1,%d0
	bpl.w   seek
	moveq   #-FR_INVALID_PARAMETER,%d0
	rts

| FRead: d0 = flags << 16 | handle, a0 = buffer, d1 = size.
xfread: jmp     EXT_FREAD

h_fread:
	move.l  %d0,%d2
	swap    %d2
	tst.w   %d2
	bne.w   xfread                  | GPU transfers
	movea.l %a0,%a6
	move.l  %d1,%d3
	jbsr    fh
	jbeq    denied
	btst    #0,F_FL(%a3)            | FA_READ
	jbeq    denied
	move.l  F_FSIZE(%a3),%d0
	sub.l   F_FPTR(%a3),%d0
	cmp.l   %d0,%d3
	jbls    1f
	move.l  %d0,%d3
1:      btst    #6,F_FL(%a3)            | FL_VIRT
	beq.w   rw                      | d2 = 0: read
	bset    #5,F_FL(%a3)            | FL_TOUCHED
	move.b  N_CUR(%a5),%d0
	jbsr    slot
	adda.l  F_FPTR(%a3),%a0
	add.l   %d3,F_FPTR(%a3)
	jbra    3f
2:      move.b  (%a0)+,(%a6)+
3:      dbra    %d3,2b
	bra.w   ok

| FWrite: d0.w = handle, a0 = buffer, d1 = size.
h_fwrite:
	movea.l %a0,%a6
	move.l  %d1,%d3
	jbsr    fh
	jbeq    denied
	btst    #1,F_FL(%a3)            | FA_WRITE
	jbeq    denied
	moveq   #1,%d2
	bsr.w   rw
	move.l  %d0,%d6
	move.l  F_FPTR(%a3),%d0
	cmp.l   F_FSIZE(%a3),%d0
	jbls    1f
	move.l  %d0,F_FSIZE(%a3)
1:      bsr.w   sync
	tst.l   %d6
	jbeq    2f
	move.l  %d6,%d0
2:      rts

| FTell / FSize: d0.w = handle. -1 if not open.
h_ftell:
	moveq   #F_FPTR,%d1
	jbra    1f
h_fsize:
	moveq   #F_FSIZE,%d1
1:      jbsr    fh
	beq.w   fail
	move.l  0(%a3,%d1.w),%d0
	rts

| FInfo: a0 = name, a1 = record, d0 bit 0 = long name wanted.
h_finfo:
	jbsr    rec
	movea.l %a0,%a2
	jbsr    is_netin
	jbne    .Lvirt
	movea.l %a2,%a0
	lea     -D_SIZE(%sp),%sp
	movea.l %sp,%a2
	bsr.w   find
	lea     D_SIZE(%sp),%sp
	tst.l   %d0
	jbmi    9f
	jbne    .Lbadname
	jbsr    fill
	bra.w   ok
.Lvirt:
	| A fake entry for the current NETIN line.
	moveq   #7,%d0
2:      clr.l   -(%sp)
	dbra    %d0,2b
	movea.l %sp,%a0
	lea     netin_sfn(%pc),%a1
	moveq   #10,%d0
3:      move.b  (%a1)+,(%a0)+
	dbra    %d0,3b
	move.b  #AM_RDO,(%a0)
	movea.l %sp,%a0
	move.w  N_CLEN(%a5),%d0
	addq.w  #1,%d0
	moveq   #28,%d1
	bsr.w   st16
	clr.b   L_LFNOK(%a5)
	jbsr    fill
	lea     32(%sp),%sp
	bra.w   ok
9:      rts

| DOpen: a0 = name.
h_dopen:
	moveq   #-1,%d6
1:      addq.w  #1,%d6
	move.w  %d6,%d0
	jbsr    dh
	jbne    1b
	cmp.w   #NDIR,%d6
	jbcc    too_many
	clr.l   L_LFN(%a5)
	move.w  %d6,-(%sp)
	bsr.w   find
	movem.w (%sp)+,%d6
	tst.l   %d0
	jbmi    9f
	jbeq    3f
	moveq   #0,%d0                  | the root
	jbra    4f
3:      moveq   #-FR_NO_PATH,%d0
	btst    #4,11(%a0)
	jbeq    9f
	bsr.w   ent_clust
4:      bsr.w   dir_start
	st      D_OPEN(%a2)
	move.l  %d6,%d0
9:      rts

| DRead: d0 = flags << 16 | handle, a0 = record. At the end of the
| directory, returns -FR_NO_FILE with empty names.
h_dread:
	jbsr    dh
	jbeq    bad_object
	movea.l %a0,%a1
	swap    %d0
	jbsr    rec
	suba.l  %a3,%a3
	moveq   #0,%d4
	bsr.w   dir_scan
	jbeq    2f
	jbsr    fill
	bsr.w   dir_next
	bra.w   ok
2:      movea.l L_REC(%a5),%a0
	clr.b   9(%a0)
	move.l  L_LFN(%a5),%d0
	jbeq    3f
	movea.l %d0,%a0
	clr.b   (%a0)
3:      moveq   #-FR_NO_FILE,%d0
	rts

| DClose: d0.w = handle.
h_dclose:
	jbsr    dh
	jbeq    bad_object
	clr.b   D_OPEN(%a2)
	bra.w   ok

| Reset: d0.w = flags. Does not return.
h_reset:
	or.w    #GDH_RESET_KEY,%d0
	move.w  %d0,RESET(%a4)
1:      jbra    1b

| SetLED: d0 bit 0.
h_setled:
	and.w   #1,%d0
	move.w  %d0,LED(%a4)
	bra.w   ok

| DebugString: a0 = string. Sends bytes up to the NUL; gives up if the
| transmitter stays full.
h_debug:
1:      moveq   #0,%d1
	move.b  (%a0)+,%d1
	jbeq    9f
	move.w  #TX_TIMEOUT,%d0
2:      moveq   #GDH_UART_TX_FULL,%d2
	and.w   UART_STAT(%a4),%d2
	jbeq    3f
	subq.w  #1,%d0
	jbne    2b
	rts
3:      move.w  %d1,UART_DATA(%a4)
	jbra    1b
9:      rts
