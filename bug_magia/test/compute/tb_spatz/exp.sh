cd $BUGHUNT/out/compute/tb_spatz; ./build.sh EXP || exit 1
printf '%s\n' fp,fpnc fp,fpnc,lmul fp,fpnc,ld,st,lmul fp,fpnc,ld,over,lmul > $TMPDIR/cl
i=0; for s in 1 1000; do for st in 0 30; do while read c; do echo "$c $s $st"; done < $TMPDIR/cl; done; done | xargs -P 8 -L1 bash -c 'FUZZ_SHRINK=1 FUZZ_DIR=$TMPDIR/e_$0_$1_$2 timeout 120 python3 fuzz.py EXP $1 40 $0 +stall=$2 | grep -v "^- \|^== "'
