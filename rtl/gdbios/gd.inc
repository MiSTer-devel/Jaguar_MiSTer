| Shared definitions for the GameDrive BIOS blob.
|
| Register use inside the blob:
|   a4  hardware window base ($F16000), a5  state block G
| Both stay fixed for the whole call. Routines list what else they clobber.

#include "gdhw.h"
#undef GDH_REG16
#define GDH_REG16(a) (a)

	.equ    HW_BASE,        0xF16000
	.equ    SD_LBA_HI,      GDH_SD_LBA_HI - HW_BASE
	.equ    SD_LBA_LO,      GDH_SD_LBA_LO - HW_BASE
	.equ    SD_CMD,         GDH_SD_CMD - HW_BASE
	.equ    SD_STAT,        GDH_SD_STAT - HW_BASE
	.equ    PAGES,          GDH_PAGES_HI - HW_BASE
	.equ    ROM_CTL,        GDH_ROM_CTL - HW_BASE
	.equ    PAGE_SEL,       GDH_PAGE_SEL - HW_BASE
	.equ    UART_DATA,      GDH_UART_DATA - HW_BASE
	.equ    UART_STAT,      GDH_UART_STAT - HW_BASE
	.equ    LED,            GDH_LED - HW_BASE
	.equ    RESET,          GDH_RESET - HW_BASE
	.equ    SCRATCH,        0x400       | GDH_SCRATCH
	.equ    BUF0,           0x800       | GDH_SECBUF0
	.equ    G,              0xF16C00    | GDH_BIOSRAM: state block G
	.equ    EXT,            0xF16040    | GDH_EXT: extension ROM, its jump table
	.equ    EXT_FREAD,      EXT + 16
	.equ    EXT_WAIT,       EXT + 20
	.equ    IRQ,            GDH_IRQ - HW_BASE
	.equ    SERIAL_IDX,     GDH_SERIAL_IDX - HW_BASE
	.equ    SERIAL_DATA,    GDH_SERIAL_DATA - HW_BASE
	.equ    BUF1,           0xA00       | GDH_SECBUF1

| Busy-wait bounds, in poll loops of about 4 us.
	.equ    SD_TIMEOUT,     0x60000
	.equ    TX_TIMEOUT,     0x2000

| FatFs result codes, returned negated.
	.equ    FR_DISK_ERR,            1
	.equ    FR_NOT_READY,           3
	.equ    FR_NO_FILE,             4
	.equ    FR_NO_PATH,             5
	.equ    FR_INVALID_NAME,        6
	.equ    FR_DENIED,              7
	.equ    FR_EXIST,               8
	.equ    FR_INVALID_OBJECT,      9
	.equ    FR_WRITE_PROTECTED,     10
	.equ    FR_TOO_MANY_OPEN_FILES, 18
	.equ    FR_INVALID_PARAMETER,   19

| FOpen mode bits (FatFs) and the extra flags kept in F_FL.
	.equ    FA_READ,        0x01
	.equ    FA_WRITE,       0x02
	.equ    FA_CREATE_NEW,  0x04
	.equ    FA_CREATE_ALWAYS, 0x08
	.equ    FA_OPEN_ALWAYS, 0x10
	.equ    FA_SEEKEND,     0x20
	.equ    FA_CREATE,      FA_CREATE_NEW + FA_CREATE_ALWAYS + FA_OPEN_ALWAYS
	.equ    FL_TOUCHED,     0x20        | virtual file was read
	.equ    FL_VIRT,        0x40
	.equ    FL_OPEN,        0x80

| Directory entry attributes.
	.equ    AM_RDO,         0x01
	.equ    AM_VOL,         0x08
	.equ    AM_LFN,         0x0F
	.equ    AM_DIR,         0x10
	.equ    AM_ARC,         0x20

	.equ    NFILE,          5           | the GameDrive takes five
	.equ    NDIR,           2

| Open file.
	.equ    F_FL,           0           | FL_* | FA_READ + FA_WRITE, 0 when free
	.equ    F_DIDX,         1           | entry index in F_DSECT, low 4 bits
	.equ    F_DSECT,        2           | sector holding the directory entry
	.equ    F_SCLUST,       6
	.equ    F_CLUST,        10          | cluster of F_FPTR, or of F_FPTR-1 on a boundary
	.equ    F_FSIZE,        14
	.equ    F_FPTR,         18
	.equ    F_SIZE,         22

| Directory cursor.
	.equ    D_OPEN,         0
	.equ    D_IDX,          2           | entry number from the start
	.equ    D_CLUST,        4           | 0 for the FAT16 root area
	.equ    D_SECT,         8           | 0 once past the end
	.equ    D_SIZE,         12

| Sector cache record: tag, buffer select, dirty.
	.equ    C_TAG,          0
	.equ    C_SEL,          4           | 0 or GDH_SD_BUF1
	.equ    C_DIRTY,        6

| State block G. Handles come first so they can be indexed with d8(a5,dn);
| everything up to L_FSI is cleared on a media change.
	.equ    FILES,          0
	.equ    DIRS,           FILES + NFILE * F_SIZE
	.equ    C0,             DIRS + NDIR * D_SIZE    | data and directory sectors
	.equ    C1,             C0 + 8                  | FAT sectors
	.equ    NRUN,           8
	.equ    RUN_MIN,        16                      | seeks this many clusters in walk without a record
	.equ    RUNS,           C1 + 8                  | chains known contiguous: first cluster, clusters
	.equ    RUN_NEXT,       RUNS + NRUN * 8         | slot the next new chain takes
	.equ    L_FSI,          RUN_NEXT + 2            | FSInfo free count dropped
	.equ    V_FATBASE,      L_FSI + 2
	.equ    V_FATSZ,        V_FATBASE + 4
	.equ    V_DIRBASE,      V_FATSZ + 4             | FAT16 root sector, FAT32 root cluster
	.equ    V_DATABASE,     V_DIRBASE + 4
	.equ    V_NCL,          V_DATABASE + 4          | data clusters
	.equ    V_VOLID,        V_NCL + 4
	.equ    V_LAST,         V_VOLID + 4             | last allocated cluster
	.equ    V_BMASK,        V_LAST + 4              | cluster bytes - 1
	.equ    V_FSINFO,       V_BMASK + 4             | FAT32 FSInfo sector
	.equ    V_ROOTENTS,     V_FSINFO + 4
	.equ    V_MOUNTED,      V_ROOTENTS + 2
	.equ    V_FAT32,        V_MOUNTED + 1
	.equ    V_CSH,          V_FAT32 + 1             | log2 sectors per cluster
	.equ    V_CMASK,        V_CSH + 1
	.equ    V_ESH,          V_CMASK + 1             | log2 FAT entry bytes
	.equ    V_NFATS,        V_ESH + 1
	.equ    V_INITED,       V_NFATS + 1
	.equ    L_LFNOK,        V_INITED + 1            | scanned entry has a valid long name
	.equ    L_SFN,          L_LFNOK + 1             | 8.3 name, [11] set if valid
	.equ    L_EIDX,         L_SFN + 12
	.equ    N_ALIVE,        L_EIDX + 1              | a line has arrived since Init
	.equ    L_ESECT,        N_ALIVE + 1             | found entry or first free slot
	.equ    L_LFN,          L_ESECT + 4             | long name output, or 0
	.equ    L_FP,           L_LFN + 4               | file being opened
	.equ    L_REC,          L_FP + 4                | caller info record
	.equ    L_MODE,         L_REC + 4
	.equ    L_H,            L_MODE + 2
	.equ    N_NDONE,        L_H + 2                 | other slot holds a complete line
	.equ    N_DROP,         N_NDONE + 1             | skipping an over-long line
	.equ    N_CUR,          N_DROP + 1              | NETIN slot being served
	.equ    N_CLEN,         N_CUR + 2
	.equ    N_NLEN,         N_CLEN + 2

| GPU read state, shared with the GPU handler (gpuread.s: GS = $F16E00).
	.equ    GS,             0x200
	.equ    GS_LEFT,        GS          | sectors still to copy, the one in flight included
	.equ    GS_DST,         GS + 4      | where the next one goes (FAsyncPos)
	.equ    GS_LAST,        GS + 8      | bytes copied from the last sector, a multiple of 4
	.equ    GS_BUF,         GS + 12     | buffer of the sector in flight: 0 or 0x200
	.equ    GS_ACTIVE,      GS + 16
	.equ    GS_HANDLER,     GS + 20     | GD_InitGPURead has run
	.if N_NLEN + 2 > GS
	.error "state block G runs into the GPU read state"
	.endif
	.equ    G_SIZE,         GS + 24
	.if G_SIZE > 1024
	.error "state block G does not fit the BIOS RAM"
	.endif
