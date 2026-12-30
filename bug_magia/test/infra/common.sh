# Sourced by the run.sh of each testbench: builds tb.sv on the OLD (HEAD) or NEW (working tree) RTL and runs it
set -eu
V=${1:?usage: run.sh OLD|NEW}
M=$BUGHUNT/infra
R=$M/.bender/git/checkouts
TB=$(cd "$(dirname "$0")" && pwd)
OBJ=$TB/obj_$V${2:+_$2}
cd $M
set +eu; source $MMAP/scripts/env.sh > /dev/null 2>&1; set -eu
mkdir -p $OBJ/src

: > $OBJ/run.f
for i in common_cells-9e86aa7d32be867b axi-d9b1c9e2b697ad6b register_interface-d99b5a8bea25e7b0 obi-d599a43618ffa0c7; do
  echo "+incdir+$R/$i/include" >> $OBJ/run.f
done

# src <ip checkout> <file>...: adds files to the build, from HEAD for OLD
src() {
  local ip=$1 f; shift
  for f in "$@"; do
    if [ $V = OLD ]; then
      git -C $R/$ip show HEAD:$f > $OBJ/src/$(basename $f); echo $OBJ/src/$(basename $f) >> $OBJ/run.f
    else
      echo $R/$ip/$f >> $OBJ/run.f
    fi
  done
}

# run [verilator options]
run() {
  echo $TB/tb.sv >> $OBJ/run.f
  verilator --binary --timing --assert -Wno-fatal -Wno-lint -Wno-style -Wno-UNOPTFLAT -Wno-BLKANDNBLK -Wno-MULTIDRIVEN \
    -DCOMMON_CELLS_ASSERTS_OFF -DVERILATOR "$@" \
    -y $R/common_cells-9e86aa7d32be867b/src -y $R/common_cells-9e86aa7d32be867b/src/deprecated -y $R/tech_cells_generic-f438fbeea5549eb1/src/rtl \
    --top-module tb --Mdir $OBJ -j 2 -f $OBJ/run.f > $OBJ/build.log 2>&1 \
    || { grep -m12 '%Error' $OBJ/build.log; exit 1; }
  $OBJ/Vtb ${SIMARGS:-} | tee $OBJ/run.log
  grep -q '^PASS' $OBJ/run.log
}
