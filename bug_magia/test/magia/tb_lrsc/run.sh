#!/usr/bin/env bash
# MCS unlock (lr.w, sc.w) with an amoswap of another tile in between: run.sh OLD loses the swap, run.sh NEW passes
source "$(dirname "$0")/../common.sh"
src $R/obi-d599a43618ffa0c7 src/obi_atop_resolver.sv
run
