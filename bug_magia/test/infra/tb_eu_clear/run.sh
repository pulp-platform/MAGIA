source "$(dirname "$0")/../common.sh"
E=event_unit_flex-5ffd4ba36c562df6
echo "$R/$E/tb/xbar_periph_bus.sv" >> $OBJ/run.f
src $E rtl/event_unit_core.sv
run
