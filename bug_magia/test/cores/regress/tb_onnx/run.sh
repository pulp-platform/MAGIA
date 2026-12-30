#!/bin/bash
# run.sh <OLD|NEW>: ONNX tasks that failed on Spatz, run it on a node with ../tb_spatz/job.sh 1 8G 0:10:00 "tb_onnx/run.sh NEW"
cd $(dirname $0); [ -x ../tb_spatz/obj_$1/Vtb ] || ../tb_spatz/build.sh $1 || exit 2
python3 onnx.py $1 gemm instancenorm layernorm
