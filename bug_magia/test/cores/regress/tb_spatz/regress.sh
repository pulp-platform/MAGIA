#!/bin/bash
# regress.sh <OLD|NEW> <programs per class> [plusargs]: all classes of random programs
cd $(dirname $0); export V=$1 N=$2; shift 2; export P="$*" TMPDIR=${TMPDIR:-/tmp}
xargs -P ${SLURM_CPUS_PER_TASK:-1} -I{} bash -c 'FUZZ_DIR=$TMPDIR/fz_$V/{} FUZZ_SHRINK=${FUZZ_SHRINK:-1} timeout ${T:-900} python3 fuzz.py $V ${S:-1} $N {} $P > $TMPDIR/{}.$V.log 2>&1; grep -v "^- \|^$\|^== seed" $TMPDIR/{}.$V.log' < ${CL:-classes.txt}
