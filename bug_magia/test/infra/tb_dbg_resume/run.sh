source "$(dirname "$0")/../common.sh"
D=riscv-dbg-095ae04b5112fbde
src $D src/dm_pkg.sv debug_rom/debug_rom.sv debug_rom/debug_rom_one_scratch.sv src/dm_csrs.sv src/dm_mem.sv src/dm_sba.sv src/dm_top.sv
run
