#!/bin/bash
# patches.sh: <module>.patch = the checkout against HEAD plus out/compute/<module>.patch, checked in both directions
cd $(dirname $0); C=$PWD/../../compute/.bender/git/checkouts; B=$PWD/../compute; O=$PWD; W=$(mktemp -d ${TMPDIR:-/tmp}/pXXXX)
for g in $C/{cv32e40px,spatz,obi}-*[0-9a-f]; do
  [ -d $g ] || continue
  n=$(basename $g); n=${n%-*}; mkdir -p $W/$n; git -C $g archive HEAD | tar x -C $W/$n
  ( cd $W/$n; git init -q; [ -f $B/$n.patch ] && git apply $B/$n.patch; git add -A -f; git -c user.name=x -c user.email=x commit -qm base
    for f in $(git -C $g diff --name-only HEAD); do cp $g/$f $f; done
    git diff > $O/$n.patch ); git -C $g apply --check -R $O/$n.patch && echo "$n ok: $(git -C $W/$n diff --shortstat)"
done
rm -r $W
