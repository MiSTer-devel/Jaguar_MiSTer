/* BASE only moves the image; the build links twice to prove the bytes match. */
OUTPUT_ARCH(m68k)
ENTRY(_start)

SECTIONS
{
	. = BASE;
	.text : {
		KEEP(*(.text.start))
		*(.text .text.*)
		*(.rodata .rodata.*)
		. = ALIGN(2);
	}
	.data : { *(.data .data.*) }
	.bss : {
		__bss_start = .;
		*(.bss .bss.* COMMON)
		. = ALIGN(2);
		_end = .;
	}
	/DISCARD/ : { *(.comment) *(.note*) *(.eh_frame*) }
}

ASSERT(SIZEOF(.data) == 0, "initialised data is not allowed")
ASSERT(_end - _start <= 4096, "blob exceeds the 4096-byte install buffer")
