// MiSTer GameDrive hardware seen by our BIOS blob, in the $F16000 window.
//
//   $F16000-$F1600F  install handshake (SPI status/data, unchanged)
//   $F16010-$F16037  control registers, word access only
//   $F16040-$F163FF  BIOS extension ROM
//   $F16400-$F167FF  scratch RAM, byte/word/long
//   $F16800-$F169FF  sector buffer 0
//   $F16A00-$F16BFF  sector buffer 1
//   $F16C00-$F16FFF  BIOS state RAM
#ifndef GDHW_H
#define GDHW_H

#define GDH_REG16(a) (*(volatile unsigned short *)(a))

// Sector LBA, write high word then low word.
#define GDH_SD_LBA_HI   GDH_REG16(0xF16010)
#define GDH_SD_LBA_LO   GDH_REG16(0xF16012)

// Cart bank shown in each 1 MB window $800000-$DFFFFF, a nibble per window,
// window 0 lowest. Each word applies as written; the high word holds windows 4
// and 5. Reset 0x543210.
#define GDH_PAGES_HI    GDH_REG16(0xF16014)
#define GDH_PAGES_LO    GDH_REG16(0xF16016)

// Write: start a transfer. Ignored while busy.
#define GDH_SD_CMD      GDH_REG16(0xF1601C)
#define GDH_SD_READ        0x0001   // image sector -> buffer
#define GDH_SD_WRITE       0x0002   // buffer -> image sector
#define GDH_SD_READ_NEXT   0x0004   // sector LBA + 1 -> buffer, the LBA moving on
#define GDH_SD_BUF1        0x0100   // use buffer 1 instead of 0
#define GDH_SD_CLR_CHANGED 0x8000   // clear GDH_SD_CHANGED

// Read: status.
#define GDH_SD_STAT     GDH_REG16(0xF1601C)
#define GDH_SD_BUSY        0x0001
#define GDH_SD_ERROR       0x0002   // last command failed (no image, or write to read-only)
#define GDH_SD_MOUNTED     0x0004
#define GDH_SD_READONLY    0x0008
#define GDH_SD_CHANGED     0x0010   // set on every mount or unmount

// Image size in 512-byte sectors.
#define GDH_SD_SIZE_HI  GDH_REG16(0xF16018)
#define GDH_SD_SIZE_LO  GDH_REG16(0xF1601A)

// Write: queue a byte for transmit, dropped if the FIFO is full.
// Read: pop a received byte. Bit 15 set when the byte is valid.
#define GDH_UART_DATA   GDH_REG16(0xF16020)
#define GDH_UART_VALID     0x8000

#define GDH_UART_STAT   GDH_REG16(0xF16022)
#define GDH_UART_TX_FULL   0x0001
#define GDH_UART_TX_EMPTY  0x0002   // FIFO empty and shifter idle
#define GDH_UART_RX_AVAIL  0x0004
#define GDH_UART_RX_OVER   0x0008   // receive FIFO overflowed, cleared by reading this register

// Bit 0 drives the MiSTer user LED.
#define GDH_LED         GDH_REG16(0xF16024)

// Writing GDH_RESET_KEY | flags requests a console reset.
#define GDH_RESET       GDH_REG16(0xF16026)
#define GDH_RESET_KEY      0x5200

// Reads GDH_ID_MAGIC and the contract version.
#define GDH_ID          GDH_REG16(0xF16028)
#define GDH_ID_MAGIC       0x4D47   // 'MG'
#define GDH_VERSION     GDH_REG16(0xF1602A)

// Bit 0 lets console writes to $800000-$DFFFFF reach the cart image.
// Cleared on console reset.
#define GDH_ROM_CTL     GDH_REG16(0xF1602E)
#define GDH_ROM_WE         0x0001

// Single window: write the window number (0-5), then its bank (0-15).
#define GDH_PAGE_SEL    GDH_REG16(0xF16030)
#define GDH_PAGE_BANK   GDH_REG16(0xF16032)

// Sector interrupt to Jerry's external interrupt (GPU reads). Write: bit 0 enables it, and
// any write clears a pending one. Read: bit 0 enabled, bit 1 pending.
#define GDH_IRQ         GDH_REG16(0xF16034)
#define GDH_IRQ_EN         0x0001
#define GDH_IRQ_PEND       0x0002

// Cart serial, 16 bytes made from the FPGA's chip ID: write a word number (0-7), read that word.
#define GDH_SERIAL_IDX  GDH_REG16(0xF16036)
#define GDH_SERIAL_DATA GDH_REG16(0xF16038)

// BIOS extension ROM, code linked here, reached from the blob.
#define GDH_EXT         ((volatile unsigned short *)0xF16040)

#define GDH_SCRATCH     ((volatile unsigned char *)0xF16400)
#define GDH_SCRATCH_SIZE 1024
#define GDH_SECBUF0     ((volatile unsigned char *)0xF16800)
#define GDH_SECBUF1     ((volatile unsigned char *)0xF16A00)
#define GDH_BIOSRAM     ((volatile unsigned char *)0xF16C00)
#define GDH_BIOSRAM_SIZE 1024

#endif
