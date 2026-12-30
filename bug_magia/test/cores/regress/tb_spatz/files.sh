# files.sh <OLD|NEW> <out file list>: sources of the tile, OLD takes the committed version of every changed file
R=$BUGHUNT/compute
sed -e "s#$MMAP/n_v-mesh#$R#" $MMAP/lint/synth.f |
  grep -vE "define\+(SYNTHESIS|REDMULE_HWPE_SYNTH)" > $2.all
if [ $1 = OLD ]; then
  d=$2.old; mkdir -p $d
  for g in $R $R/.bender/git/checkouts/{spatz,redmule,cv32e40px,fpnew}-*[0-9a-f]; do
    [ -d $g ] || continue
    for f in $(git -C $g diff --name-only HEAD); do
      n=$d/$(basename $f); git -C $g show HEAD:$f > $n; sed -i "s#^$g/$f\$#$n#" $2.all
    done
  done
fi
mv $2.all $2
