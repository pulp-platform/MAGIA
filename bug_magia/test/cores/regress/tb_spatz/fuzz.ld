ENTRY(_start)
SECTIONS {
  . = 0x8C000000;
  .text : { *(.text.start) *(.text*) }
  . = 0x20000000;
  .data : { *(.data*) }
}
