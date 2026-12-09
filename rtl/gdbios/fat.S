| FAT16/FAT32 on 512-byte sectors, through the GameDrive sector window.
|
| Status returns are d0 = 0 or a negative FatFs code, with the flags set
| from d0, unless a routine says otherwise.

#include "gd.inc"

	.text
	.globl  ret0, ret_disk, ld16, ld32, st16, st32, flush_all, mount, sect_d
	.globl  dent, ent, ent_clust, dir_start, dir_next, dir_scan
	.globl  skip_sep, make_sfn, find, create, free_chain, rw, seek, sync

| --- Little-endian fields ------------------------------------------------
| These take the field at a0+d1.w, which may be odd.

| d0 = long at a0+d1.w. ld16 sets only the low word of d0.
ld32:   move.b  3(%a0,%d1.w),%d0
	lsl.w   #8,%d0
	move.b  2(%a0,%d1.w),%d0
	swap    %d0
ld16:   move.b  1(%a0,%d1.w),%d0
	lsl.w   #8,%d0
	move.b  0(%a0,%d1.w),%d0
	rts

| Zero-extended word.
ld16z:  moveq   #0,%d0
	jbra    ld16

| Stores d0 at a0+d1.w. st16 keeps d0; st32 leaves its halves swapped.
st32:   jbsr    st16
	swap    %d0
	addq.w  #2,%d1
	jbsr    st16
	subq.w  #2,%d1
	rts
st16:   move.b  %d0,0(%a0,%d1.w)
	ror.w   #8,%d0
	move.b  %d0,1(%a0,%d1.w)
	ror.w   #8,%d0
	rts

| --- Sector engine ---------------------------------------------------------

| Waits until the engine is idle. Returns d0 = the error bit, also set if
| busy never drops; flags follow d0. Clobbers d0.
wait_idle:
	move.l  %d1,-(%sp)
	moveq   #SD_TIMEOUT >> 16,%d1
	swap    %d1
1:      move.w  SD_STAT(%a4),%d0
	btst    #0,%d0                  | GDH_SD_BUSY
	jbeq    2f
	subq.l  #1,%d1
	jbne    1b
	moveq   #-1,%d0
2:      and.w   #GDH_SD_ERROR,%d0
	move.l  (%sp)+,%d1
	tst.w   %d0
	rts

| Runs sector command d0.w on LBA d1. Z set on success. Clobbers d0.
| The long write puts the high LBA word first, as the 68000 always does.
hwio:
	move.w  %d0,-(%sp)
	jbsr    wait_idle
	move.l  %d1,SD_LBA_HI(%a4)
	move.w  (%sp)+,SD_CMD(%a4)
	jbra    wait_idle

| Writes back cache record a1 if dirty. FAT sectors go to every FAT copy.
| Z set on success. Clobbers d0.
flush:
	tst.b   C_DIRTY(%a1)
	jbeq    9f
	movem.l %d1-%d2,-(%sp)
	moveq   #1,%d2
	tst.w   C_SEL(%a1)
	jbeq    1f
	move.b  V_NFATS(%a5),%d2
1:      move.l  C_TAG(%a1),%d1
2:      moveq   #GDH_SD_WRITE,%d0
	or.w    C_SEL(%a1),%d0
	jbsr    hwio
	jbne    3f
	add.l   V_FATSZ(%a5),%d1
	subq.b  #1,%d2
	jbne    2b
	clr.b   C_DIRTY(%a1)
3:      movem.l (%sp)+,%d1-%d2
9:      rts

ret0:   moveq   #0,%d0
	rts
ret_disk:
	moveq   #-FR_DISK_ERR,%d0
	rts

| Writes back both buffers; status in d0. Clobbers d0/a1.
flush_all:
	lea     C1(%a5),%a1
	jbsr    flush
	jbne    ret_disk
	lea     C0(%a5),%a1
	jbsr    flush
	jbne    ret_disk
	jbra    ret0

| Loads sector d1 through cache record a1 (sect_d: data, sect_f: FAT).
| Returns the buffer in a0 with Z clear, or Z set on an I/O error.
| Keeps d1. Clobbers d0/a0/a1.
sect_f: lea     C1(%a5),%a1
	jbra    sect
sect_d: lea     C0(%a5),%a1
sect:   cmp.l   C_TAG(%a1),%d1
	jbeq    2f
	jbsr    flush
	jbne    1f
	move.l  %d1,C_TAG(%a1)
	moveq   #GDH_SD_READ,%d0
	or.w    C_SEL(%a1),%d0
	jbsr    hwio
	jbeq    2f
1:      moveq   #-1,%d0
	move.l  %d0,C_TAG(%a1)
	moveq   #0,%d0
	rts
2:      move.w  C_SEL(%a1),%d0
	add.w   %d0,%d0                 | buffer 1 sits 0x200 above buffer 0
	lea     BUF0(%a4),%a0
	adda.w  %d0,%a0
	move.l  %a0,%d0
	rts

| --- Mount -----------------------------------------------------------------

| Z set if sector a0 ends in the boot signature. Clobbers d0/d1.
sig:    move.w  #510,%d1
	jbsr    ld16
	cmp.w   #0xAA55,%d0
	rts

| Z set if sector a0 is a FAT boot record. Clobbers d0/d1.
vbr:    jbsr    sig
	jbne    9f
	moveq   #11,%d1
	jbsr    ld16
	cmp.w   #512,%d0
	jbne    9f
	move.b  (%a0),%d0
	cmp.b   #0xEB,%d0
	jbeq    9f
	cmp.b   #0xE9,%d0
9:      rts

| Mounts the volume: a superfloppy, or the first MBR partition that holds
| FAT16 or FAT32. Sets V_MOUNTED. Clobbers d0-d3/a0/a1.
mount:
	clr.b   V_MOUNTED(%a5)
	clr.b   V_FAT32(%a5)
	moveq   #0,%d1
	jbsr    sect_d
	jbeq    9f
	moveq   #0,%d2                  | volume start
	jbsr    vbr
	jbeq    found
	jbsr    sig
	jbne    9f
	moveq   #0,%d3                  | partition entry offset
1:      moveq   #0,%d1
	jbsr    sect_d
	jbeq    9f
	move.w  #454,%d1
	add.w   %d3,%d1
	jbsr    ld32
	move.l  %d0,%d2
	jbeq    2f
	move.l  %d2,%d1
	jbsr    sect_d
	jbeq    9f
	jbsr    vbr
	jbeq    found
2:      add.w   #16,%d3
	cmp.w   #64,%d3
	jbne    1b
9:      rts

found:
	| Sectors per cluster: a power of two.
	moveq   #0,%d0
	move.b  13(%a0),%d0
	jbeq    9b
	move.b  %d0,%d1
	subq.b  #1,%d1
	move.b  %d1,V_CMASK(%a5)
	and.b   %d0,%d1
	jbne    9b
	moveq   #-1,%d1
3:      addq.b  #1,%d1
	lsr.b   #1,%d0
	jbne    3b
	move.b  %d1,V_CSH(%a5)
	add.b   #9,%d1
	moveq   #1,%d0
	lsl.l   %d1,%d0
	subq.l  #1,%d0
	move.l  %d0,V_BMASK(%a5)

	move.b  16(%a0),%d0
	move.b  %d0,V_NFATS(%a5)
	subq.b  #1,%d0
	cmp.b   #1,%d0
	jbhi    9b

	moveq   #17,%d1
	jbsr    ld16
	move.w  %d0,V_ROOTENTS(%a5)

	moveq   #19,%d1
	jbsr    ld16z
	tst.l   %d0
	jbne    4f
	moveq   #32,%d1
	jbsr    ld32
4:      move.l  %d0,%d3                 | total sectors

	moveq   #22,%d1
	jbsr    ld16z
	tst.l   %d0
	jbne    5f
	moveq   #36,%d1
	jbsr    ld32
5:      move.l  %d0,V_FATSZ(%a5)

	moveq   #48,%d1                 | FAT32 FSInfo sector
	jbsr    ld16z
	add.l   %d2,%d0
	move.l  %d0,V_FSINFO(%a5)
	moveq   #14,%d1
	jbsr    ld16z
	add.l   %d2,%d0
	move.l  %d0,V_FATBASE(%a5)
	move.l  V_FATSZ(%a5),%d1
	btst    #1,V_NFATS(%a5)
	jbeq    6f
	add.l   %d1,%d1
6:      add.l   %d1,%d0
	move.l  %d0,V_DIRBASE(%a5)
	moveq   #0,%d1
	move.w  V_ROOTENTS(%a5),%d1
	lsr.w   #4,%d1
	add.l   %d1,%d0
	move.l  %d0,V_DATABASE(%a5)
	sub.l   %d2,%d0                 | sectors before the data area
	sub.l   %d0,%d3
	jbls    9b
	move.b  V_CSH(%a5),%d0
	lsr.l   %d0,%d3
	move.l  %d3,V_NCL(%a5)

	| The cluster count decides the FAT type; FAT12 is not supported.
	cmp.l   #4085,%d3
	jbhi    8f
	rts
8:
	moveq   #1,%d1                  | FAT16: 2-byte entries
	moveq   #39,%d2                 | volume ID offset
	cmp.l   #65525,%d3
	jbls    7f
	st      V_FAT32(%a5)
	moveq   #44,%d1
	jbsr    ld32
	move.l  %d0,V_DIRBASE(%a5)      | root cluster
	moveq   #2,%d1
	moveq   #67,%d2
7:      move.b  %d1,V_ESH(%a5)
	| The FAT must cover every cluster.
	move.l  V_FATSZ(%a5),%d0
	neg.b   %d1
	add.b   #9,%d1
	lsl.l   %d1,%d0
	addq.l  #2,%d3
	cmp.l   %d3,%d0
	jbcs    9f
	move.w  %d2,%d1
	jbsr    ld32
	move.l  %d0,V_VOLID(%a5)
	moveq   #1,%d0
	move.l  %d0,V_LAST(%a5)
	st      V_MOUNTED(%a5)
9:      rts

| --- FAT chains ------------------------------------------------------------

| C set if d0 is a valid cluster number. Clobbers d1.
chk:    move.l  %d0,%d1
	subq.l  #2,%d1
	cmp.l   V_NCL(%a5),%d1
	rts

| d0 = first sector of cluster d0. Clobbers d1.
c2s:    subq.l  #2,%d0
	move.b  V_CSH(%a5),%d1
	lsl.l   %d1,%d0
	add.l   V_DATABASE(%a5),%d0
	rts

| a0 = FAT entry of cluster d0 in the FAT buffer, Z set on an I/O error.
| Clobbers d0/d1/a1.
fat_ptr:
	move.l  %d0,-(%sp)
	moveq   #9,%d1
	sub.b   V_ESH(%a5),%d1
	lsr.l   %d1,%d0
	move.l  %d0,%d1
	add.l   V_FATBASE(%a5),%d1
	jbsr    sect_f
	movem.l (%sp)+,%d0              | keeps the flags
	jbeq    9f
	move.b  V_ESH(%a5),%d1
	lsl.w   %d1,%d0
	and.w   #511,%d0
	adda.w  %d0,%a0
	move.l  %a0,%d1
9:      rts

| d0 = next cluster after d0; 1 on an I/O error. Clobbers d1/a0/a1.
fat_get:
	jbsr    fat_ptr
	jbeq    8f
	moveq   #0,%d1
	tst.b   V_FAT32(%a5)
	jbeq    ld16z
	jbsr    ld32
	and.l   #0x0FFFFFFF,%d0
	rts
8:      moveq   #1,%d0
	rts

| Sets the FAT entry of cluster d0 to d1, forgetting RUNS since chains can
| change. Clobbers d0/d1/a0/a1.
fat_put:
	lea     RUNS(%a5),%a0
	lea     RUN_NEXT(%a5),%a1
1:      clr.l   (%a0)+
	cmpa.l  %a1,%a0
	jbcs    1b
	move.l  %d1,-(%sp)
	jbsr    fat_ptr
	movem.l (%sp)+,%d0
	jbeq    ret_disk
	st      C1+C_DIRTY(%a5)
	moveq   #0,%d1
	tst.b   V_FAT32(%a5)
	jbne    1f
	jbsr    st16
	jbra    2f
1:      and.l   #0x0FFFFFFF,%d0
	jbsr    st32
2:      moveq   #0,%d0
	rts

| Takes a free cluster and links it after d0 (0 starts a chain). Returns
| the cluster in d0, or 0 when the volume is full; flags follow d0.
| Clobbers d1/a0/a1.
alloc:
	movem.l %d2-%d4,-(%sp)
	move.l  %d0,%d4                 | previous cluster
	move.l  V_LAST(%a5),%d2
	move.l  V_NCL(%a5),%d3
1:      addq.l  #1,%d2
	move.l  %d2,%d0
	jbsr    chk
	jbcs    2f
	moveq   #2,%d2
2:      move.l  %d2,%d0
	jbsr    fat_get
	tst.l   %d0
	jbeq    3f
	subq.l  #1,%d0                  | read error
	jbeq    8f
	subq.l  #1,%d3
	jbne    1b
8:      moveq   #0,%d0
	jbra    9f
3:      move.l  %d2,%d0
	moveq   #-1,%d1                 | end of chain
	jbsr    fat_put
	jbne    8b
	move.l  %d4,%d0
	jbeq    4f
	move.l  %d2,%d1
	jbsr    fat_put
	jbne    8b
4:      move.l  %d2,V_LAST(%a5)
	move.l  %d2,%d0
9:      movem.l (%sp)+,%d2-%d4
	rts

| Frees the chain from cluster d0. Clobbers d1/a0/a1.
free_chain:
	move.l  %d2,-(%sp)
1:      jbsr    chk
	jbcc    2f
	move.l  %d0,%d2
	jbsr    fat_get
	exg     %d0,%d2
	moveq   #0,%d1
	jbsr    fat_put
	jbne    3f
	move.l  %d2,%d0
	jbra    1b
2:      moveq   #0,%d0
3:      movem.l (%sp)+,%d2
	rts

| --- Directories -----------------------------------------------------------

| a0 = entry under cursor a2, or Z set past the end or on an I/O error.
| Clobbers d0/d1/a1.
ent:    move.l  D_SECT(%a2),%d1
	jbeq    9f
	move.w  D_IDX(%a2),%d0
| a0 = entry d0 (low 4 bits) of sector d1. Same flags and clobbers.
dent:   move.w  %d0,-(%sp)
	jbsr    sect_d
	movem.w (%sp)+,%d0
	jbeq    9f
	and.w   #15,%d0
	lsl.w   #5,%d0
	adda.w  %d0,%a0
	move.l  %a0,%d0
9:      rts

| d0 = start cluster of entry a0. Clobbers d1.
ent_clust:
	moveq   #20,%d1
	jbsr    ld16
	swap    %d0
	moveq   #26,%d1
	jbra    ld16

| Points cursor a2 at directory cluster d0 (0 = root). Clobbers d0/d1.
dir_start:
	clr.w   D_IDX(%a2)
	move.l  %d0,D_CLUST(%a2)
	jbne    1f
	move.l  V_DIRBASE(%a5),%d0
	tst.b   V_FAT32(%a5)
	jbeq    2f
	move.l  %d0,D_CLUST(%a2)
1:      jbsr    c2s
2:      move.l  %d0,D_SECT(%a2)
	rts

| Steps cursor a2 to the next entry. Z set at the end of the directory.
| Clobbers d0/d1/a0/a1.
dir_next:
	addq.w  #1,D_IDX(%a2)
	move.w  D_IDX(%a2),%d0
	jbeq    8f                      | 65536 entries
	moveq   #15,%d1
	and.w   %d0,%d1
	jbne    9f
	tst.l   D_CLUST(%a2)
	jbne    1f
	cmp.w   V_ROOTENTS(%a5),%d0
	jbcc    8f
	jbra    2f
1:      lsr.w   #4,%d0
	and.b   V_CMASK(%a5),%d0
	jbne    2f
	move.l  D_CLUST(%a2),%d0
	jbsr    fat_get
	jbsr    chk
	jbcc    8f
	move.l  %d0,D_CLUST(%a2)
	jbsr    c2s
	move.l  %d0,D_SECT(%a2)
	rts
2:      addq.l  #1,D_SECT(%a2)
9:      rts
8:      clr.l   D_SECT(%a2)
	rts

| Upper-cases ASCII letter d0.w.
up:     cmp.w   #'a',%d0
	jbcs    9f
	cmp.w   #'z',%d0
	jbhi    9f
	sub.w   #32,%d0
9:      rts

| Offsets of the 13 UCS-2 characters in a long name entry.
lfn_pos:
	.byte   1, 3, 5, 7, 9, 14, 16, 18, 20, 22, 24, 28, 30
	.even

| Scans from cursor a2 for a live entry, writing its long name to L_LFN if
| set. With a name in a3 (length d4), keeps going until the long name
| matches it or the short name matches L_SFN. Returns a0 on the entry with
| Z clear, or Z set at the end. The first free slot passed is left in
| L_ESECT/L_EIDX. Keeps a2-a3/d4. Clobbers d0-d3/d5-d7/a0/a1/a6.
dir_scan:
	clr.l   L_ESECT(%a5)
	movea.l L_LFN(%a5),%a6
.Lreset:
	moveq   #0,%d2                  | sequence number of the last long part
.Lnext:
	jbsr    ent
	jbeq    9f
	move.b  (%a0),%d0
	jbeq    1f
	cmp.b   #0xE5,%d0
	jbne    .Llive
1:      tst.l   L_ESECT(%a5)
	jbne    2f
	move.l  D_SECT(%a2),L_ESECT(%a5)
	move.b  D_IDX+1(%a2),L_EIDX(%a5)
2:      tst.b   %d0
	jbeq    9f
.Lskip:
	jbsr    dir_next
	jbne    .Lreset
9:      rts
.Lpart:
	jbsr    dir_next
	jbne    .Lnext
	rts

.Llive:
	cmp.b   #AM_LFN,11(%a0)
	jbne    .Lshort
	| Long name parts come last first; check order and checksum.
	btst    #6,%d0
	jbeq    3f
	moveq   #0x3F,%d2
	and.b   %d0,%d2
	move.b  13(%a0),%d3             | checksum
	move.w  %d2,%d6
	mulu.w  #13,%d6
	cmp.w   %d6,%d4
	sls     %d5                     | name fits: still a candidate
	move.l  %a6,%d0
	jbeq    4f
	cmp.w   #255,%d6
	jbhi    4f
	clr.b   0(%a6,%d6.w)
	jbra    4f
3:      subq.b  #1,%d2
	cmp.b   %d2,%d0
	jbne    .Lskip
	cmp.b   13(%a0),%d3
	jbne    .Lskip
4:      tst.b   %d2
	jbeq    .Lskip
	move.w  %d2,%d6
	subq.w  #1,%d6
	mulu.w  #13,%d6                 | name position of the first character
	lea     lfn_pos(%pc),%a1
	moveq   #12,%d7
5:      moveq   #0,%d0
	move.b  (%a1)+,%d0
	move.b  1(%a0,%d0.w),%d1
	lsl.w   #8,%d1
	move.b  0(%a0,%d0.w),%d1        | d1 = UCS-2 character
	move.l  %a6,%d0
	jbeq    6f
	cmp.w   #254,%d6
	jbhi    6f
	move.b  %d1,0(%a6,%d6.w)        | Latin-1 subset of UCS-2
6:      cmp.w   %d4,%d6
	jbcc    7f
	moveq   #0,%d0
	move.b  0(%a3,%d6.w),%d0
	jbsr    up
	exg     %d0,%d1
	jbsr    up
	cmp.w   %d0,%d1
	jbeq    8f
	moveq   #0,%d5
	jbra    8f
7:      jbne    8f                      | past the end of the name
	tst.w   %d1                     | must be the terminator
	jbeq    8f
	moveq   #0,%d5
8:      addq.w  #1,%d6
	dbra    %d7,5b
	jbra    .Lpart

.Lshort:
	btst    #3,11(%a0)              | volume label
	jbne    .Lskip
	cmp.b   #'.',%d0
	jbeq    .Lskip
	moveq   #0,%d1
	cmp.b   #1,%d2
	jbne    1f
	moveq   #0,%d0
	moveq   #10,%d7
	movea.l %a0,%a1
2:      ror.b   #1,%d0
	add.b   (%a1)+,%d0
	dbra    %d7,2b
	cmp.b   %d0,%d3
	seq     %d1
1:      move.b  %d1,L_LFNOK(%a5)
	move.l  %a3,%d0
	jbeq    .Lhit
	and.b   %d5,%d1
	jbne    .Lhit
	tst.b   L_SFN+11(%a5)
	jbeq    .Lskip
	lea     L_SFN(%a5),%a1
	moveq   #10,%d7
3:      cmpm.b  (%a1)+,(%a0)+
	dbne    %d7,3b
	jbne    .Lskip
	lea     -11(%a0),%a0
.Lhit:
	move.l  %a0,%d0
	rts

| --- Names and paths ---------------------------------------------------------

| Advances a3 past path separators. Clobbers d0.
skip_sep:
	move.b  (%a3)+,%d0
	cmp.b   #'/',%d0
	jbeq    skip_sep
	cmp.b   #'\\',%d0
	jbeq    skip_sep
	subq.l  #1,%a3
	rts

bad_chars:
	.asciz  "\"*+,:;<=>?[]|"
	.even

| Builds the space-padded 8.3 form of the path component at a0 in a1[0..10],
| with a1[11] set if it is a valid 8.3 name. Returns a0 at the end of the
| component. Clobbers d0/d1/d7/a6.
make_sfn:
	moveq   #10,%d0
1:      move.b  #' ',0(%a1,%d0.w)
	dbra    %d0,1b
	st      11(%a1)
	moveq   #0,%d1                  | output position
	moveq   #8,%d7                  | limit: 8 before the dot, then 11
2:      moveq   #0,%d0
	move.b  (%a0),%d0
	jbeq    9f
	cmp.b   #'/',%d0
	jbeq    9f
	cmp.b   #'\\',%d0
	jbeq    9f
	addq.l  #1,%a0
	cmp.b   #'.',%d0
	jbne    3f
	cmp.b   #8,%d7                  | first dot, after a non-empty base
	jbne    5f
	tst.b   %d1
	jbeq    5f
	moveq   #8,%d1
	moveq   #11,%d7
	jbra    2b
3:      cmp.b   #' ',%d0
	jbls    5f
	cmp.b   %d7,%d1
	jbcc    5f
	lea     bad_chars(%pc),%a6
4:      tst.b   (%a6)
	jbeq    6f
	cmp.b   (%a6)+,%d0
	jbne    4b
5:      clr.b   11(%a1)
	jbra    2b
6:      jbsr    up
	move.b  %d0,0(%a1,%d1.w)
	addq.b  #1,%d1
	jbra    2b
9:      rts

| Walks path a0 from the root with cursor a2. Returns d0 = 0 with a0 on the
| entry, 1 for the root itself, or < 0. On -FR_NO_FILE, L_SFN holds the
| missing name and L_ESECT a free slot in its directory, if one was seen.
| Clobbers d0-d7/a0/a1/a3/a6.
find:
	moveq   #-FR_NOT_READY,%d0
	tst.b   V_MOUNTED(%a5)
	jbeq    9f
	movea.l %a0,%a3
	moveq   #0,%d0
	jbsr    dir_start
	jbsr    skip_sep
	moveq   #1,%d0
	tst.b   (%a3)
	jbeq    9f
1:      movea.l %a3,%a0
	lea     L_SFN(%a5),%a1
	jbsr    make_sfn
	move.l  %a0,%d4
	sub.l   %a3,%d4                 | component length
	jbsr    dir_scan
	sne     %d2
	adda.w  %d4,%a3
	jbsr    skip_sep
	tst.b   %d2
	jbeq    3f
	moveq   #0,%d0
	tst.b   (%a3)
	jbeq    9f
	btst    #4,11(%a0)              | must be a directory to go on
	jbeq    4f
	jbsr    ent_clust
	jbsr    dir_start
	jbra    1b
3:      moveq   #-FR_NO_FILE,%d0
	tst.b   (%a3)
	jbeq    9f
4:      moveq   #-FR_NO_PATH,%d0
9:      rts

| Writes a new 8.3 entry for L_SFN into the free slot find left with cursor
| a2, growing the directory if it is full. Clobbers d0-d2/a0/a1.
create:
	tst.b   L_SFN+11(%a5)
	jbne    1f
	moveq   #-FR_INVALID_NAME,%d0
	rts
1:      tst.l   L_ESECT(%a5)
	jbne    3f
	| No free slot: add a zeroed cluster to the directory, as FatFs does.
	| The FAT16 root area cannot grow.
	tst.l   D_SECT(%a2)             | stopped early on an I/O error
	jbne    8f
	move.l  D_CLUST(%a2),%d0
	jbeq    8f
	jbsr    alloc
	jbeq    8f
	jbsr    c2s
	move.l  %d0,L_ESECT(%a5)
	clr.b   L_EIDX(%a5)
	move.l  %d0,%d1
	moveq   #0,%d2
	move.b  V_CMASK(%a5),%d2
4:      lea     C0(%a5),%a1
	jbsr    flush
	jbne    ret_disk
	move.l  %d1,C_TAG(%a1)
	st      C_DIRTY(%a1)
	lea     BUF0(%a4),%a0
	move.w  #511,%d0
5:      clr.b   (%a0)+
	dbra    %d0,5b
	addq.l  #1,%d1
	dbra    %d2,4b
3:      move.l  L_ESECT(%a5),%d1
	move.b  L_EIDX(%a5),%d0
	jbsr    dent
	jbeq    ret_disk
	lea     L_SFN(%a5),%a1
	moveq   #10,%d0
1:      move.b  (%a1)+,(%a0)+
	dbra    %d0,1b
	move.b  #AM_ARC,(%a0)+
	moveq   #19,%d0
2:      clr.b   (%a0)+
	dbra    %d0,2b
	move.b  #0x21,-8(%a0)           | modified 2026-01-01
	move.b  #0x5C,-7(%a0)
	st      C0+C_DIRTY(%a5)
	moveq   #0,%d0
9:      rts
8:      moveq   #-FR_DENIED,%d0
	rts

| --- File data -------------------------------------------------------------

| On a cluster boundary, moves file a3 to the cluster holding its pointer,
| growing the chain if d2 is set. Clobbers d0/d1/a0/a1.
step:
	move.l  F_FPTR(%a3),%d0
	and.l   V_BMASK(%a5),%d0
	jbne    ret0
	move.l  F_SCLUST(%a3),%d0
	tst.l   F_CLUST(%a3)
	jbeq    1f
	move.l  F_CLUST(%a3),%d0
	jbsr    fat_get
	moveq   #1,%d1
	cmp.l   %d1,%d0
	jbeq    ret_disk
1:      jbsr    chk
	jbcs    2f
	tst.b   %d2
	jbeq    8f
	move.l  F_CLUST(%a3),%d0
	jbsr    alloc
	jbeq    8f
	tst.l   F_SCLUST(%a3)
	jbne    2f
	move.l  %d0,F_SCLUST(%a3)
2:      move.l  %d0,F_CLUST(%a3)
	jbra    ret0
8:      moveq   #-FR_DENIED,%d0
	rts

| Moves d3 bytes between file a3 and buffer a6; d2 set writes to the file.
| Clobbers d0/d1/d3-d5/a0/a1/a6.
rw:
1:      tst.l   %d3
	jbeq    ret0
	jbsr    step
	jbne    9f
	move.l  F_CLUST(%a3),%d0
	jbsr    c2s
	move.l  F_FPTR(%a3),%d4
	and.l   V_BMASK(%a5),%d4
	moveq   #9,%d1
	lsr.l   %d1,%d4
	add.l   %d0,%d4
	move.l  %d4,%d1
	jbsr    sect_d
	jbeq    ret_disk
	move.w  F_FPTR+2(%a3),%d5
	and.w   #511,%d5
	adda.w  %d5,%a0
	moveq   #2,%d4
	lsl.w   #8,%d4
	sub.w   %d5,%d4                 | room left in this sector
	cmp.l   %d3,%d4
	jbls    2f
	move.l  %d3,%d4
2:      add.l   %d4,F_FPTR(%a3)
	sub.l   %d4,%d3
	tst.b   %d2
	jbeq    3f
	exg     %a0,%a6
	st      C0+C_DIRTY(%a5)
3:      subq.w  #1,%d4
4:      move.b  (%a0)+,(%a6)+
	dbra    %d4,4b
	tst.b   %d2
	jbeq    1b
	exg     %a0,%a6
	jbra    1b
9:      rts

| Writes the size and start cluster into the directory entry of file a3,
| then flushes: data first, then the FAT, then the entry.
| Clobbers d0/d1/a0/a1.
sync:
	move.l  F_DSECT(%a3),%d1
	move.b  F_DIDX(%a3),%d0
	jbsr    dent
	jbeq    ret_disk
	move.l  F_FSIZE(%a3),%d0
	moveq   #28,%d1
	jbsr    st32
	move.l  F_SCLUST(%a3),%d0
	moveq   #26,%d1
	jbsr    st16
	swap    %d0
	moveq   #20,%d1
	jbsr    st16
	or.b    #AM_ARC,11(%a0)
	st      C0+C_DIRTY(%a5)
	jbra    flush_all

| Moves file a3 to offset d0. Past the end a writable file grows. The chain
| is walked only past the part RUNS already knows to be contiguous, and that
| part grows as the walk goes. Clobbers d0-d3/a0/a1.
seek:
	move.l  %d0,%d3
	moveq   #FA_WRITE,%d2
	and.b   F_FL(%a3),%d2
	jbne    1f
	cmp.l   F_FSIZE(%a3),%d3
	jbls    1f
	move.l  F_FSIZE(%a3),%d3
1:      clr.l   F_CLUST(%a3)
	clr.l   F_FPTR(%a3)
	btst    #6,F_FL(%a3)            | FL_VIRT
	jbeq    10f
	move.l  %d3,F_FPTR(%a3)
	jbra    ret0
10:     movem.l %d4-%d5/%a2,-(%sp)
	moveq   #0,%d4                  | not growing a run
	move.l  F_SCLUST(%a3),%d0
	jbeq    2f
	move.l  %d3,%d5
	jbeq    2f
	moveq   #9,%d1
	add.b   V_CSH(%a5),%d1          | log2 cluster bytes
	subq.l  #1,%d5
	lsr.l   %d1,%d5                 | index of the cluster holding byte d3 - 1
	cmp.l   #RUN_MIN,%d5
	jbcs    2f                      | a short walk: not worth a record
	jbsr    run_find
	movea.l %a1,%a2
	moveq   #9,%d1
	add.b   V_CSH(%a5),%d1
	move.l  %d5,%d0
	move.l  4(%a2),%d5
	cmp.l   %d5,%d0
	jbcc    5f
	add.l   F_SCLUST(%a3),%d0       | inside the run
	move.l  %d0,F_CLUST(%a3)
	move.l  %d3,F_FPTR(%a3)
	jbra    2f
5:      move.l  %d5,%d0                 | from the run's last cluster on
	subq.l  #1,%d0
	add.l   F_SCLUST(%a3),%d0
	move.l  %d0,F_CLUST(%a3)
	lsl.l   %d1,%d5
	move.l  %d5,F_FPTR(%a3)
	moveq   #1,%d4
2:      move.l  F_FPTR(%a3),%d0
	cmp.l   %d3,%d0
	jbcc    3f
	move.l  F_CLUST(%a3),%d5
	jbsr    step
	jbne    9f
	tst.b   %d4
	jbeq    6f
	addq.l  #1,%d5
	cmp.l   F_CLUST(%a3),%d5
	sne     %d4                     | (a break ends the run)
	addq.b  #1,%d4                  | 1 while contiguous
	jbeq    6f
	addq.l  #1,4(%a2)
6:      move.l  %d3,%d0
	sub.l   F_FPTR(%a3),%d0
	move.l  V_BMASK(%a5),%d1
	addq.l  #1,%d1
	cmp.l   %d1,%d0
	jbls    4f
	move.l  %d1,%d0
4:      add.l   %d0,F_FPTR(%a3)
	jbra    2b
3:      movem.l (%sp)+,%d4-%d5/%a2
	cmp.l   F_FSIZE(%a3),%d0
	jbls    ret0
	move.l  %d0,F_FSIZE(%a3)
	jbra    sync
9:      movem.l (%sp)+,%d4-%d5/%a2
	rts

| a1 = the RUNS record of the chain starting at cluster d0, a new one of
| length 1 if it has none. Clobbers d1.
run_find:
	lea     RUNS(%a5),%a1
	moveq   #NRUN - 1,%d1
1:      cmp.l   (%a1),%d0
	jbeq    9f
	addq.l  #8,%a1
	dbra    %d1,1b
	moveq   #NRUN - 1,%d1
	and.b   RUN_NEXT(%a5),%d1
	addq.b  #1,RUN_NEXT(%a5)
	lsl.w   #3,%d1
	lea     RUNS(%a5),%a1
	adda.w  %d1,%a1
	move.l  %d0,(%a1)
	moveq   #1,%d1
	move.l  %d1,4(%a1)
9:      rts
