ENTRY(_start)
SECTIONS {
  . = 0x8C000000;
  .text   : { *(.text.start) *(.text*) }
  .rodata : { *(.rodata*) *(.srodata*) *(.data*) *(.sdata*) }
  . = 0x20000000;
  .bss (NOLOAD) : { *(.bss*) *(.sbss*) *(COMMON) }
}
