/* The BIOS extension, linked where the window ROM shows it. */
OUTPUT_ARCH(m68k)
ENTRY(_ext)

SECTIONS
{
	. = 0xF16040;
	.text : {
		KEEP(*(.text.start))
		*ext.o(.text .text.* .rodata .rodata.*)
		. = ALIGN(4);
		*gpuread.o(.text)
		. = ALIGN(2);
	}
	.data : { *(.data .data.*) }
	.bss : { *(.bss .bss.* COMMON) }
	/DISCARD/ : { *(.comment) *(.note*) *(.eh_frame*) }
}

ASSERT(SIZEOF(.data) == 0 && SIZEOF(.bss) == 0, "the extension ROM holds code only")
ASSERT(ADDR(.text) + SIZEOF(.text) <= 0xF16400, "the extension does not fit its ROM")
ASSERT(gpu_handler_end - gpu_handler <= 224, "the GPU handler must fit the 224 bytes games give it")
