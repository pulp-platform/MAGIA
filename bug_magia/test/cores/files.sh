# files.sh <OLD|NEW> <out file list>: sources of the tile, OLD takes HEAD plus the patches of out/compute for every changed file
R=$BUGHUNT/compute
B=$BUGHUNT/out/compute
sed -e "s#$MMAP/n_v-mesh#$R#" $MMAP/lint/synth.f |
  grep -vE "define\+(SYNTHESIS|REDMULE_HWPE_SYNTH)" > $2.all
if [ $1 = OLD ]; then
  for g in $R $R/.bender/git/checkouts/{spatz,redmule,cv32e40px,fpnew,obi}-*[0-9a-f]; do
    [ -d $g ] || continue
    n=$(basename $g); n=${n%-*}; [ $g = $R ] && n=MAGIA
    d=$2.old/$n; rm -r $d 2> /dev/null; mkdir -p $d
    for f in $(git -C $g diff --name-only HEAD); do
      mkdir -p $d/$(dirname $f); git -C $g show HEAD:$f > $d/$f; sed -i "s#^$g/$f\$#$d/$f#" $2.all
    done
    # Files that only the new patches change are not in the old ones
    [ -f $B/$n.patch ] && (cd $d && GIT_CEILING_DIRECTORIES=$PWD/.. git apply $(cd $d; find . -type f | sed 's#^\./#--include=#') $B/$n.patch)
  done
fi
mv $2.all $2
