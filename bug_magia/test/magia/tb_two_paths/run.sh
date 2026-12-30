#!/usr/bin/env bash
# amoadd.w of Spatz (own L1) and of the other cores or tiles on the same word: it fails on OLD and on NEW, there is no patch
source "$(dirname "$0")/../common.sh"
echo $M/hw/tile/converters/obi2hci.sv >> $OBJ/run.f
echo $M/hw/tile/converters/hci2obi.sv >> $OBJ/run.f
run
