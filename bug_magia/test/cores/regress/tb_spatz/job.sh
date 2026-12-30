#!/bin/bash
# job.sh <cpus> <memory> <time> <command...>: run a command on a node, in the environment of the project
c=$1 m=$2 t=$3; shift 3
exec srun -n 1 -c $c --mem=$m --time=$t -J bh_compute bash -c '
  export TMPDIR=${SCRATCH:-/tmp}/bh_compute_$SLURM_JOB_ID; mkdir -p $TMPDIR; export OMP_NUM_THREADS=1
  cd $BUGHUNT/compute && source $MMAP/scripts/env.sh > /dev/null 2>&1
  cd $BUGHUNT/out/compute; '"$*"'; r=$?; cd /; rm -r $TMPDIR; exit $r'
