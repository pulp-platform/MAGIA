#!/usr/bin/env python3
"""waves.py [case...]: the instant where the error of each case is born, from the waveforms of OLD and NEW.

The first time one of the chosen signals differs between the two is printed with the values of both.
The input files stay in waves/, so the same waveform can be made again with obj_OLD_vcd/Vtb (WAVES=1 ./build.sh OLD).
"""
import os
import random
import re
import subprocess
import sys

names = sys.argv[1:]
sys.argv = ["x", "OLD", "1", "1"]
import cases
import fuzz

fuzz.PLUS = []
HERE = fuzz.HERE
CC = "tb.i_dut.gen_spatz_cc_no_rvd.i_spatz_cc."
P = CC + "i_spatz."
CTRL, VFU, LSU, SLD = P + "i_controller.", P + "i_vfu.", P + "i_vlsu.", P + "i_vsldu."
REQ = [CTRL + "spatz_req_valid_o", CTRL + "spatz_req_o.id", CTRL + "spatz_req_o.op", CTRL + "spatz_req_o.vd"]
WB = [VFU + x for x in ("vrf_we_o", "vrf_waddr_o", "vrf_wbe_o", "vrf_wdata_o", "vfu_rsp_valid_o", "vfu_rsp_o.id")]
SIG = {
    "widen_tail": [VFU + "widening_upper_q", VFU + "tail_mask", VFU + "vrf_rdata_masked", VFU + "operand1", VFU + "operand2"] + WB[:4],
    "widen_special": [VFU + "widening_upper_q", VFU + "operand1", VFU + "operand2", VFU + "wide_operand1", VFU + "wide_operand2"] + WB[:4],
    "fpu_to_ipu": [VFU + "spatz_req.op", VFU + "spatz_req.vl", VFU + "result_tag.id", VFU + "is_fpu_busy", VFU + "stall"] + WB,
    "fpu_order": [VFU + "spatz_req.op", VFU + "spatz_req.id", VFU + "result_tag.id", VFU + "result_valid", VFU + "is_fpu_busy", VFU + "stall"] + WB[:2] + WB[4:],
    "cmp_next": [VFU + "spatz_req.op", VFU + "spatz_req.id", VFU + "result_tag.id", VFU + "result_valid", VFU + "stall"] + WB,
    "red_load": [VFU + "reduction_state_q", VFU + "vrf_rvalid_i", VFU + "reduction_operand_ready_q", VFU + "reduction_q", VFU + "in_ready", VFU + "result_valid"] + WB[3:],
    "red_ipu": [VFU + "reduction_state_q", VFU + "is_ipu_busy", VFU + "reduction_q", VFU + "result_ready", VFU + "result_valid"] + WB,
    "war": REQ + [CTRL + "scoreboard_q", LSU + "vrf_we_o"] + WB[:2] + [VFU + "vrf_raddr_o", VFU + "vrf_rvalid_i"],
    "lmul_raw": REQ + [CTRL + "scoreboard_q", LSU + "vrf_we_o", LSU + "vrf_waddr_o", VFU + "vrf_raddr_o", VFU + "vrf_rvalid_i"],
    "vl0": REQ + [CTRL + "spatz_req_o.vl", CTRL + "running_insn_q", VFU + "vrf_we_o", LSU + "vlsu_rsp_valid_o"],
    "store_rsp": [LSU + x for x in ("commit_insn_valid", "commit_insn_q.id", "commit_insn_q.is_load", "coalesce_q.rsp_valid", "coalesce_commit", "spatz_mem_finished_o", "vlsu_rsp_valid_o", "vlsu_rsp_o.id")] + [CTRL + "running_insn_q"],
    "masked_load": [LSU + x for x in ("state_q", "commit_insn_q.id", "commit_insn_q.vm", "v0_t_read_done", "vrf_id_o", "vrf_re_o", "vrf_rvalid_i", "vlsu_rsp_valid_o")] + [CTRL + "running_insn_q"],
    "masked_store": [LSU + x for x in ("state_q", "commit_insn_q.id", "mem_counter_q", "vm_masking", "v0_t_read_done", "spatz_mem_req_valid", "spatz_mem_req_ready", "mem_req_strb")],
    "store_store": [LSU + x for x in ("commit_insn_q.id", "commit_operation_valid", "rob_push", "rob_wdata", "rob_empty", "spatz_mem_req_valid", "spatz_mem_req_ready", "mem_req_data", "mem_req_strb")],
    "vmv_s_x": [VFU + "spatz_req.op", VFU + "spatz_req.id", VFU + "result_ready", VFU + "result_valid", VFU + "vrf_wvalid_i", VFU + "is_ipu_busy", CTRL + "running_insn_q"] + WB,
    "slide_waw": REQ + [SLD + x for x in ("vreg_operations_finished", "vrf_req_valid_q", "vrf_wvalid_i", "vsldu_rsp_valid_o", "vsldu_rsp_o.id", "vrf_waddr_o")],
    "slideup": REQ + [CTRL + "spatz_req_o.rs1", CTRL + "running_insn_q", SLD + "vrf_we_o", SLD + "vrf_waddr_o", SLD + "vrf_wbe_o", SLD + "vsldu_rsp_valid_o"],
    "index_word": [LSU + x for x in ("mem_spatz_req.op_mem.ew", "vs2_elem_id_q", "mem_idx_counter_q", "mem_counter_en", "vrf_rvalid_i", "vrf_rdata_i", "spatz_mem_req_valid", "spatz_mem_req_ready", "mem_req_lvalid")],
}
SIG["narrow_mask"] = [VFU + x for x in ("result_tag.id", "result_tag.narrowing", "result_tag.narrowing_upper", "operand_v0_t_q", "vreg_wbe_pre")] + WB[:4]
S = CC + "i_snitch."
SIG["unsupported"] = [S + x for x in ("inst_addr_o", "inst_data_i", "illegal_inst", "acc_qvalid_o", "acc_qready_i")] + [VFU + "spatz_req.op", VFU + "vrf_we_o", VFU + "vrf_waddr_o", VFU + "vrf_wdata_o"]
cases.CASES["unsupported"] = ([cases.E16, "vmseq.vv v8, v16, v16"], [0])
C_SIG = {
    "scalar": [VFU + "spatz_req.op", VFU + "spatz_req.op_arith.is_scalar", VFU + "fpu_vectorial_op", VFU + "fpu_int_fmt", VFU + "operand1", VFU + "operand2", VFU + "result", VFU + "vfu_rsp_valid_o", VFU + "vfu_rsp_o.result"],
    "obi_order": ["tb.obi_req.req", "tb.obi_rsp.gnt", "tb.obi_rsp.rvalid", "tb.obi_rsp.r.rdata", "tb.i_dut.gen_reqrsp32_to_obi32.i_snitch_reqrsp_to_obi32.reqrsp_req_i.p_ready", "tb.i_dut.gen_reqrsp32_to_obi32.i_snitch_reqrsp_to_obi32.reqrsp_rsp_o.p_valid", "tb.hci_req[0].req", "tb.hci_rsp[0].gnt", "tb.hci_rsp[0].r_valid"],
}


def wave(exe, args, want):
    """{signal: [(time, value)]} of the wanted signals, structs and arrays take every member below"""
    f = f"{fuzz.WORK}/{os.getpid()}.vcd"
    subprocess.run([exe, *args, f"+vcd={f}"], capture_output=True, text=True)
    scope, ids, t, out = [], {}, 0, {}
    with open(f) as v:
        for line in filter(None, map(str.strip, v)):
            if line.startswith("$scope"): scope.append(line.split()[2])
            elif line.startswith("$upscope"): scope.pop()
            elif line.startswith("$var"):
                w = line.split()
                n = ".".join(scope + [w[4]]).replace("TOP.", "", 1)
                if any(n == x or n.startswith((x + ".", x + "[")) for x in want):
                    ids.setdefault(w[3], []).append(n)
                    out[n] = []
            elif line[0] == "#": t = int(line[1:])
            elif line[0] in "01xz" and line[1:].strip() in ids:
                for n in ids[line[1:].strip()]: out[n].append((t, line[0]))
            elif line[0] == "b":
                b, i = line[1:].split()
                for n in ids.get(i, ()): out[n].append((t, "%x" % int(b.replace("x", "0").replace("z", "0"), 2)))
    os.remove(f)
    return out


def at(h, t):
    v = None
    for u, x in h:
        if u > t: break
        v = x
    return v


def compare(name, args, want):
    o, n = (wave(f"{HERE}/obj_{v}_vcd/Vtb", args, want) for v in ("OLD", "NEW"))
    first = {}
    for s in o:
        if s not in n: continue
        for t in sorted({u for u, _ in o[s]} | {u for u, _ in n[s]}):
            if at(o[s], t) != at(n[s], t):
                first[s] = t
                break
    missing = [w for w in want if not any(x == w or x.startswith((w + ".", w + "[")) for x in o)]
    print(f"\n## {name}: {' '.join(args)}" + (f"\n  not found: {missing}" if missing else ""))
    if not first:
        print("  no difference in the chosen signals")
        return
    t0 = min(first.values())
    print(f"  first difference at {t0 / scale:g} ns")
    for s in sorted(first, key=first.get)[:10]:
        t = first[s]
        print(f"  {t / scale:>7g} ns  {s}: OLD {at(o[s], t)} NEW {at(n[s], t)}")
    print("  same until then: " + ", ".join(f"{s}={at(o[s], t0)}" for s in o if s in n and first.get(s, 1e18) > t0)[:900])


scale = 1000.0  # The VCD counts ps
if __name__ == "__main__":
    os.makedirs(f"{HERE}/waves", exist_ok=True)
    for name in names or [*C_SIG, *SIG]:
        if name in C_SIG:
            compare(name, [f"+hex={HERE}/{name}.hex"] + (["+l1_block=12", "+timeout=1200"] if name == "obi_order" else []), C_SIG[name])
            continue
        prog, stalls = cases.CASES[name]
        for stall, seed in [(s, x) for s in stalls for x in range(1, 13 if s else 2)]:
            fuzz.PLUS = [f"+stall={stall}", f"+verilator+seed+{seed}"]
            if fuzz.run(prog, fuzz.data(random.Random(seed)), f"wave_{name}"): break
        for e in ("hex", "l1", "S"):
            open(f"{HERE}/waves/{name}.{e}", "w").write(open(f"{fuzz.WORK}/wave_{name}.{e}").read())
        compare(name, [f"+hex={HERE}/waves/{name}.hex", f"+l1hex={HERE}/waves/{name}.l1", "+timeout=6000"] + fuzz.PLUS, SIG[name])
