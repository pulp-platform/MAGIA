# Copyright 2026 ETH Zurich, University of Bologna and Fondazione Chips-IT.
# Licensed under the Apache License, Version 2.0, see LICENSE for details.
# SPDX-License-Identifier: Apache-2.0
#
# Author: Luca Balboni, Fondazione Chips-IT
"""mutants.py <fix> <dir>: writes in dir the patched files with one fix taken out, prints 'path copy' for files.sh"""
import glob
import os
import sys

R = glob.glob(os.environ["BUGHUNT"] + "/compute/.bender/git/checkouts/redmule-*[0-9a-f]")[0] + "/rtl/"
S = "redmule_scheduler.sv"
FIX = {
    "RM2": [(S, "w_config.w_rows_iter-H &&", "w_config.w_rows_iter-(NumPipeRegs+1) &&")],
    "RM3": [(S, "_o.pad_nan = x_config.stage_1_op != FPU_FMADD", "_o.pad_nan = 1'b0"),
            (S, "_o.pad_nan = w_config.stage_1_op != FPU_FMADD", "_o.pad_nan = 1'b0")],
    "RM5": [("redmule_ctrl.sv", "= current == REDMULE_FINISHED;\n\n  assign clear_o", "= flgs_streamer_i.z_stream_sink_flags.done && ~set_offset_q;\n\n  assign clear_o")],
    "RM6": [(S, "y_cols_iter_en = flgs_z_buffer_i.y_pushed", "y_cols_iter_en = flgs_z_buffer_i.empty")],
    "RM7": [(S, "else if(clear_i || cntrl_scheduler_i.rst) begin\n      x_shift_offs_q", "else if(clear_i) begin\n      x_shift_offs_q")],
    "RM8": [(S, "check_x_valid_en  = ~x_done", "check_x_valid_en  = 1'b0")],
    "RM9": [(S, "assign z_avail_counter_d = z_avail_counter_q == z_avail_height-1", "assign z_avail_counter_d = z_avail_counter_q == z_height-1"),
            (S, "&& z_avail_counter_q == z_avail_height-1", "&& z_avail_counter_q == z_height-1")],
    "RM11": [(S, "~x_config_empty && x_rows_iter_en", "x_rows_iter_en")],
}

if __name__ == "__main__":
    name, d = sys.argv[1:]
    os.makedirs(d, exist_ok=True)
    text = {}
    for f, new, old in FIX[name]:
        text.setdefault(f, open(R + f).read())
        assert text[f].count(new) == 1, new
        text[f] = text[f].replace(new, old)
    for f, t in text.items():
        open(f"{d}/{f}", "w").write(t)
        print(R + f, f"{d}/{f}")
