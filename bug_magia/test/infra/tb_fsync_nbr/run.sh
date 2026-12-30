source "$(dirname "$0")/../common.sh"
F=fractal_sync-8592f54707963036
echo "+incdir+$R/$F/hw" >> $OBJ/run.f; echo "+incdir+$R/$F" >> $OBJ/run.f; echo "+incdir+$R/$F/hw/include" >> $OBJ/run.f
src $F hw/fractal_sync_pkg.sv hw/fractal_sync_neighbor.sv
run
