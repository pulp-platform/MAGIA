source "$(dirname "$0")/../common.sh"
F=fractal_sync-8592f54707963036
echo "+incdir+$R/$F/hw" >> $OBJ/run.f; echo "+incdir+$R/$F" >> $OBJ/run.f
echo "+incdir+$R/$F/hw/include" >> $OBJ/run.f; echo "+incdir+$R/$F/hw/trees" >> $OBJ/run.f
src $F hw/fractal_sync_pkg.sv hw/fractal_sync_{fifo,arbiter,mp_rf,mp_cam,local_rf,remote_rf,rf,cc,rx,tx,neighbor,1d,2d,pipeline}.sv \
  hw/trees/fractal_sync_{2x2,4x4,8x8,16x16}.sv
# Second argument: tiles per side, 4 by default. Modes: all, uniq (one id per open barrier), api (fsync_mm_api.h calls)
N=${2:-4}
ERR=0
export SIMARGS="+mode=api"
run -DTREE=fractal_sync_${N}x${N} -DTREE_PKG=fractal_sync_${N}x${N}_pkg -GN=$N || ERR=1
for m in uniq all; do
  $OBJ/Vtb +mode=$m | tee $OBJ/run_$m.log
  grep -q '^PASS' $OBJ/run_$m.log || ERR=1
done
exit $ERR
