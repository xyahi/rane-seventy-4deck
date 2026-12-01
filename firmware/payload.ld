SECTIONS {
 . = 0x140af2e0;
 .firmware : { KEEP(*(.entry)) KEEP(*(.receive)) *(.text*) *(.rodata*) }
 /DISCARD/ : { *(.ARM.exidx*) *(.ARM.extab*) *(.comment) *(.note*) }
}
