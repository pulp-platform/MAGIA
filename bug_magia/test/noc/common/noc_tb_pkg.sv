/*
 * Copyright (C) 2026 ETH Zurich, University of Bologna and Fondazione Chips-IT
 *
 * Licensed under the Solderpad Hardware License, Version 0.51
 * (the "License"); you may not use this file except in compliance
 * with the License. You may obtain a copy of the License at
 *
 *     http://solderpad.org/licenses/SHL-0.51
 *
 * Unless required by applicable law or agreed to in writing, software, hardware
 * and materials distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 * SPDX-License-Identifier: SHL-0.51
 *
 * Author: Luca Balboni, Fondazione Chips-IT
 *
 * NoC types and configuration of the MAGIA 4x4 mesh for the block testbenches
 */

`include "axi/typedef.svh"
`include "floo_noc/typedef.svh"

package noc_tb_pkg;
  import floo_pkg::*;

  // Must match hw/mesh/noc/magia_noc_pkg.sv for N_TILES = 16
  typedef struct packed {
    logic [2:0] x;
    logic [1:0] y;
    logic [0:0] port_id;
  } id_t;

  typedef logic [31:0]  addr_t;
  typedef logic [31:0]  ndata_t;
  typedef logic [3:0]   nstrb_t;
  typedef logic [5:0]   nid_t;
  typedef logic [255:0] wdata_t;
  typedef logic [31:0]  wstrb_t;
  typedef logic [2:0]   wid_t;
  typedef struct packed {
    logic [31:0] collective_mask;
    logic [3:0]  collective_op;
  } user_t;

  `AXI_TYPEDEF_ALL_CT(axi_n, axi_n_req_t, axi_n_rsp_t, addr_t, nid_t, ndata_t, nstrb_t, user_t)
  `AXI_TYPEDEF_ALL_CT(axi_w, axi_w_req_t, axi_w_rsp_t, addr_t, wid_t, wdata_t, wstrb_t, user_t)
  `FLOO_TYPEDEF_HDR_T(hdr_t, id_t, id_t, nw_ch_e, logic, id_t, collect_op_t)

  localparam axi_cfg_t AxiCfgN = '{AddrWidth: 32, DataWidth: 32, UserWidth: 36, InIdWidth: 6, OutIdWidth: 3};
  localparam axi_cfg_t AxiCfgW = '{AddrWidth: 32, DataWidth: 256, UserWidth: 36, InIdWidth: 3, OutIdWidth: 3};

  `FLOO_TYPEDEF_NW_CHAN_ALL(axi, req, rsp, wide, axi_n, axi_w, AxiCfgN, AxiCfgW, hdr_t)
  `FLOO_TYPEDEF_NW_LINK_ALL(req, rsp, wide, req, rsp, wide)
  `FLOO_RED_TYPEDEF_REQ_RSP_LINK(narrow, ndata_t, narrow_req, narrow_rsp)
  `FLOO_RED_TYPEDEF_REQ_RSP_LINK(wide, wdata_t, wide_req, wide_rsp)

  // Must match RouteCfg in hw/mesh/noc/floo_axi_nw_mesh_4x4_noc.sv
  localparam collective_cfg_t CollCfg = '{
    OpCfg: '{EnFpAdd: 1'b0, EnFpMul: 1'b0, EnFpMin: 1'b0, EnFpMax: 1'b0, default: 1'b1},
    NarrRedCfg: '{RdPipelineDepth: 0, CutOffloadIntf: 1'b0},
    WideRedCfg: RedDefaultCfg
  };
endpackage
