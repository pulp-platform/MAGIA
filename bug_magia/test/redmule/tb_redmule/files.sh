# files.sh <OLD|NEW|RMx> <out file list>: sources of the tile, OLD takes the committed version of every changed file,
# RMx the patched files without the fix RMx
R=$BUGHUNT/compute
sed -e "s#$MMAP/n_v-mesh#$R#" $MMAP/lint/synth.f |
  grep -vE "define\+(SYNTHESIS|REDMULE_HWPE_SYNTH)" > $2.all
if [ $1 = OLD ]; then
  d=$2.old; mkdir -p $d
  for g in $R/.bender/git/checkouts/{redmule,hwpe-ctrl,hwpe-stream}-*[0-9a-f]; do
    for f in $(git -C $g diff --name-only HEAD); do
      n=$d/$(basename $f); git -C $g show HEAD:$f > $n; sed -i "s#^$g/$f\$#$n#" $2.all
    done
  done
fi
case $1 in RM*)
  while read f n; do sed -i "s#^$f\$#$n#" $2.all; done < <(python3 $(dirname $2)/mutants.py $1 $2.d);;
esac
mv $2.all $2
