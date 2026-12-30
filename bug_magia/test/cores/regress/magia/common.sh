# Sourced by the run.sh of each testbench: builds tb.sv on the OLD (HEAD) or NEW (working tree) RTL and runs it
set -eu
V=${1:?usage: run.sh OLD|NEW}
M=$BUGHUNT/magia
R=$M/.bender/git/checkouts
F=$MMAP/lint/synth.f
TB=$(cd "$(dirname "$0")" && pwd)
OBJ=$TB/obj_$V
cd $M
set +eu; source $MMAP/scripts/env.sh > /dev/null 2>&1; set -eu
mkdir -p $OBJ/src

# Include folders, defines and packages of the real build, taken from the copy
sed "s#$MMAP/n_v-mesh#$M#" $F > $OBJ/all.f
grep '^+' $OBJ/all.f | grep -v 'define+SYNTHESIS' > $OBJ/run.f
for p in $(grep -e '_pkg\.sv$' -e '/hw/mesh/noc/.*_noc\.sv$' $OBJ/all.f); do
  case $p in
    *_pkg.sv) echo $p >> $OBJ/run.f ;;
    # Only the package of the generated network, not its router module
    *) sed '/^endpackage/q' $p > $OBJ/src/$(basename $p); echo $OBJ/src/$(basename $p) >> $OBJ/run.f ;;
  esac
done

# src <git root> <file>: adds a file to the build, from HEAD for OLD
src() {
  if [ $V = OLD ]; then
    git -C $1 show HEAD:$2 > $OBJ/src/$(basename $2); echo $OBJ/src/$(basename $2) >> $OBJ/run.f
  else
    case $2 in *obi_atop_resolver.sv) echo $TB/../src/obi_atop_resolver.sv;; *) echo $1/$2;; esac >> $OBJ/run.f
  fi
}

run() {
  echo ${TBFILE:-$TB/tb.sv} >> $OBJ/run.f
  verilator --binary --timing --assert -Wno-fatal -Wno-lint -Wno-style -Wno-UNOPTFLAT -Wno-BLKANDNBLK \
    -DCOMMON_CELLS_ASSERTS_OFF -y $R/common_cells-9e86aa7d32be867b/src \
    -y $R/tech_cells_generic-f438fbeea5549eb1/src/rtl -y $R/obi-d599a43618ffa0c7/src -y $M/hw/tile/converters \
    --top-module tb --Mdir $OBJ -j 2 -f $OBJ/run.f > $OBJ/build.log 2>&1 \
    || { grep -m12 '%Error' $OBJ/build.log; exit 1; }
  $OBJ/Vtb | tee $OBJ/run.log
  grep -q '^PASS' $OBJ/run.log
}
