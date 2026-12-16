/*
 * Copyright (C) 2023-2024 ETH Zurich and University of Bologna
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
 * Authors: Alessandro Nadalini <alessandro.nadalini3@unibo.it>
 *          Victor Isachi <victor.isachi@unibo.it>
 * 
 * MAGIA L2 memory wrapper
*/

`include "axi/assign.svh"

`ifndef MAGIA_L2_MEM_SIZE
  `define MAGIA_L2_MEM_SIZE 32'h0200_0000
`endif

`ifdef MAGIA_L2_ROUTERS
  `define MAGIA_L2_ROUTERS_EN 1'b1
`else
  `define MAGIA_L2_ROUTERS_EN 1'b0
`endif

module magia_l2_mem_wrapper
  `ifndef TARGET_STANDALONE_TILE
  import magia_noc_pkg::*;
  `else
  import floo_axi_nw_mesh_1x2_noc_pkg::*;
  `endif
  import floo_pkg::*;
#(
   parameter int unsigned   NumPorts = 32,
   parameter time           ApplDelay = 0ps,
   parameter time           AcqDelay = 0ps,
   /// memory_island only: size in bytes (power of 2), see the header
   parameter int unsigned   L2MemSize        = `MAGIA_L2_MEM_SIZE,
   /// memory_island only: under a narrow/wide bank conflict, the wide side
   /// wins after this many cycles (0: narrow always wins)
   parameter int unsigned   WidePriorityWait = 1,
   /// One FlooNoC router per row between the mesh and the L2 chimneys
   parameter bit            L2Routers        = `MAGIA_L2_ROUTERS_EN
) (
   input  logic                      clk_i,
   input  logic                      rst_ni,
   input  floo_req_t  [NumPorts-1:0] noc_req_i,
   output floo_rsp_t  [NumPorts-1:0] noc_rsp_o,
   output floo_req_t  [NumPorts-1:0] noc_req_o,
   input  floo_rsp_t  [NumPorts-1:0] noc_rsp_i,
   input  floo_wide_t [NumPorts-1:0] noc_wide_i,
   output floo_wide_t [NumPorts-1:0] noc_wide_o
);

  // AXI narrow bus out of the chimneys, before the stdout sink
  magia_pkg::axi_narrow_l2_req_t [NumPorts-1:0] l2_noc_narrow_req;
  magia_pkg::axi_narrow_l2_rsp_t [NumPorts-1:0] l2_noc_narrow_rsp;

  // AXI bus for L2 memory
  magia_pkg::axi_narrow_l2_req_t [NumPorts-1:0] l2_narrow_data_req;
  magia_pkg::axi_narrow_l2_rsp_t [NumPorts-1:0] l2_narrow_data_rsp;

  axi_wide_data_mst_req_t   [NumPorts-1:0] l2_wide_data_req;
  axi_wide_data_mst_rsp_t   [NumPorts-1:0] l2_wide_data_rsp;

  // Chimney NoC links (out: chimney -> network, in: network -> chimney)
  floo_req_t  [NumPorts-1:0] ni_req_out,  ni_req_in;
  floo_rsp_t  [NumPorts-1:0] ni_rsp_out,  ni_rsp_in;
  floo_wide_t [NumPorts-1:0] ni_wide_out, ni_wide_in;

  for(genvar i=0; i<NumPorts; i++) begin: gen_L2_ni
    floo_nw_chimney #(
      .AxiCfgN              ( AxiCfgN                                  ),
      .AxiCfgW              ( AxiCfgW                                  ),
      .ChimneyCfgN          ( set_ports(ChimneyDefaultCfg, 1'b1, 1'b0) ),
      .ChimneyCfgW          ( set_ports(ChimneyDefaultCfg, 1'b1, 1'b0) ),
      .RouteCfg             ( RouteCfg                                 ),
      .id_t                 ( id_t                                     ),
      .rob_idx_t            ( rob_idx_t                                ),
      .hdr_t                ( hdr_t                                    ),
`ifndef TARGET_STANDALONE_TILE
    .sam_rule_t           ( collective_sam_rule_t                    ),
    .sam_idx_t            ( collective_idx_t                         ),
    .mask_sel_t           ( collective_mask_sel_t                    ),
    .Sam                  ( CollectiveSam                            ),
`else
    .sam_rule_t           ( sam_rule_t                               ),
    .Sam                  ( Sam                                      ),
`endif
      .axi_narrow_in_req_t  ( axi_narrow_data_slv_req_t                ),
      .axi_narrow_in_rsp_t  ( axi_narrow_data_slv_rsp_t                ),
      .axi_narrow_out_req_t ( axi_narrow_data_mst_req_t                ),
      .axi_narrow_out_rsp_t ( axi_narrow_data_mst_rsp_t                ),
      .user_narrow_struct_t ( axi_narrow_data_slv_user_t      ),
      .axi_wide_in_req_t    ( axi_wide_data_slv_req_t       ),
      .axi_wide_in_rsp_t    ( axi_wide_data_slv_rsp_t       ),
      .axi_wide_out_req_t   ( axi_wide_data_mst_req_t       ),
      .axi_wide_out_rsp_t   ( axi_wide_data_mst_rsp_t       ),
      .user_wide_struct_t   ( axi_wide_data_slv_user_t      ),
      .floo_req_t           ( floo_req_t                               ),
      .floo_rsp_t           ( floo_rsp_t                               ),
      .floo_wide_t          ( floo_wide_t                              )
    ) L2_ni (
      .clk_i                ( clk_i                     ),
      .rst_ni               ( rst_ni                    ),
      .test_enable_i        ( 1'b0                      ),
      .sram_cfg_i           ( '0                        ),
      .axi_narrow_in_req_i  ( '0                        ),
      .axi_narrow_in_rsp_o  (                           ),
      .axi_narrow_out_req_o ( l2_noc_narrow_req[i]      ),
      .axi_narrow_out_rsp_i ( l2_noc_narrow_rsp[i]      ),
      .axi_wide_in_req_i    ( '0                        ),
      .axi_wide_in_rsp_o    (                           ),
      .axi_wide_out_req_o   ( l2_wide_data_req[i]       ),
      .axi_wide_out_rsp_i   ( l2_wide_data_rsp[i]       ),
      .id_i                 ( '{x: 0, y: i, port_id: 0} ),
      .route_table_i        ( '0                        ),
      .floo_req_o           ( ni_req_out[i]             ),
      .floo_rsp_i           ( ni_rsp_in[i]              ),
      .floo_wide_o          ( ni_wide_out[i]            ),
      .floo_req_i           ( ni_req_in[i]              ),
      .floo_rsp_o           ( ni_rsp_out[i]             ),
      .floo_wide_i          ( ni_wide_in[i]             )
    );
  end


  /*******************************************************/
  /**          L2 routers (one per row, x = 0)          **/
  /*******************************************************/

  if (L2Routers) begin : gen_l2_routers
    // Router ports (floo_pkg::route_direction_e): 0 North (y+1), 1 East
    // (mesh row), 2 South (y-1), 3 West (unused), 4 Eject (L2 chimney)
    floo_req_t  [NumPorts-1:0][4:0] rt_req_in,  rt_req_out;
    floo_rsp_t  [NumPorts-1:0][4:0] rt_rsp_in,  rt_rsp_out;
    floo_wide_t [NumPorts-1:0][4:0] rt_wide_in, rt_wide_out;

    for (genvar i = 0; i < NumPorts; i++) begin : gen_router
      magia_tile_pkg::red_wide_req_t   offload_wide_req;
      magia_tile_pkg::red_narrow_req_t offload_narrow_req;

      floo_nw_router #(
        .AxiCfgN          ( AxiCfgN                          ),
        .AxiCfgW          ( AxiCfgW                          ),
        .RouteAlgo        ( XYRouting                        ),
        .NumRoutes        ( 5                                ),
        .NumInputs        ( 5                                ),
        .NumOutputs       ( 5                                ),
        .InFifoDepth      ( 2                                ),
        .OutFifoDepth     ( 2                                ),
        .NoLoopback       ( 1'b0                             ),
        .CollectiveCfg    ( RouteCfg.CollectiveCfg           ),
        .id_t             ( id_t                             ),
        .hdr_t            ( hdr_t                            ),
        .floo_req_t       ( floo_req_t                       ),
        .floo_rsp_t       ( floo_rsp_t                       ),
        .floo_wide_t      ( floo_wide_t                      ),
        .red_wide_req_t   ( magia_tile_pkg::red_wide_req_t   ),
        .red_wide_rsp_t   ( magia_tile_pkg::red_wide_rsp_t   ),
        .red_narrow_req_t ( magia_tile_pkg::red_narrow_req_t ),
        .red_narrow_rsp_t ( magia_tile_pkg::red_narrow_rsp_t )
      ) i_l2_router (
        .clk_i                ( clk_i                     ),
        .rst_ni               ( rst_ni                    ),
        .test_enable_i        ( 1'b0                      ),
        .id_i                 ( '{x: 0, y: i, port_id: 0} ),
        .id_route_map_i       ( '0                        ),
        .floo_req_i           ( rt_req_in[i]              ),
        .floo_rsp_o           ( rt_rsp_out[i]             ),
        .floo_req_o           ( rt_req_out[i]             ),
        .floo_rsp_i           ( rt_rsp_in[i]              ),
        .floo_wide_i          ( rt_wide_in[i]             ),
        .floo_wide_o          ( rt_wide_out[i]            ),
        // No reductions target the L2 column
        .offload_wide_req_o   ( offload_wide_req          ),
        .offload_wide_rsp_i   ( '0                        ),
        .offload_narrow_req_o ( offload_narrow_req        ),
        .offload_narrow_rsp_i ( '0                        )
      );

      // 0: North neighbour (y+1), connected to its South port
      if (i < NumPorts-1) begin : gen_north
        assign rt_req_in[i][0]  = rt_req_out[i+1][2];
        assign rt_rsp_in[i][0]  = rt_rsp_out[i+1][2];
        assign rt_wide_in[i][0] = rt_wide_out[i+1][2];
      end else begin : gen_no_north
        assign rt_req_in[i][0]  = '0;
        assign rt_rsp_in[i][0]  = '0;
        assign rt_wide_in[i][0] = '0;
      end

      // 1: East, the West port of mesh row i
      assign noc_req_o[i]     = rt_req_out[i][1];
      assign rt_rsp_in[i][1]  = noc_rsp_i[i];
      assign noc_wide_o[i]    = rt_wide_out[i][1];
      assign rt_req_in[i][1]  = noc_req_i[i];
      assign noc_rsp_o[i]     = rt_rsp_out[i][1];
      assign rt_wide_in[i][1] = noc_wide_i[i];

      // 2: South neighbour (y-1), connected to its North port
      if (i > 0) begin : gen_south
        assign rt_req_in[i][2]  = rt_req_out[i-1][0];
        assign rt_rsp_in[i][2]  = rt_rsp_out[i-1][0];
        assign rt_wide_in[i][2] = rt_wide_out[i-1][0];
      end else begin : gen_no_south
        assign rt_req_in[i][2]  = '0;
        assign rt_rsp_in[i][2]  = '0;
        assign rt_wide_in[i][2] = '0;
      end

      // 3: West, unused
      assign rt_req_in[i][3]  = '0;
      assign rt_rsp_in[i][3]  = '0;
      assign rt_wide_in[i][3] = '0;

      // 4: Eject, the L2 chimney of row i
      assign rt_req_in[i][4]  = ni_req_out[i];
      assign rt_rsp_in[i][4]  = ni_rsp_out[i];
      assign rt_wide_in[i][4] = ni_wide_out[i];
      assign ni_req_in[i]     = rt_req_out[i][4];
      assign ni_rsp_in[i]     = rt_rsp_out[i][4];
      assign ni_wide_in[i]    = rt_wide_out[i][4];
    end
  end else begin : gen_no_l2_routers
    // Each chimney sits directly on the West port of its row
    assign noc_req_o  = ni_req_out;
    assign ni_rsp_in  = noc_rsp_i;
    assign noc_wide_o = ni_wide_out;
    assign ni_req_in  = noc_req_i;
    assign noc_rsp_o  = ni_rsp_out;
    assign ni_wide_in = noc_wide_i;
  end

  /*******************************************************/
  /**                   stdout sink                     **/
  /*******************************************************/

  localparam logic [19:0] StdoutPage = 20'hFFFF0;

  for (genvar i = 0; i < NumPorts; i++) begin : gen_stdout_sink
    magia_pkg::axi_narrow_l2_req_t [1:0] demux_req;
    magia_pkg::axi_narrow_l2_rsp_t [1:0] demux_rsp;

    axi_demux_simple #(
      .AxiIdWidth  ( magia_pkg::L2_ID_W             ),
      .AtopSupport ( 1'b1                           ),
      .axi_req_t   ( magia_pkg::axi_narrow_l2_req_t ),
      .axi_resp_t  ( magia_pkg::axi_narrow_l2_rsp_t ),
      .NoMstPorts  ( 2                              ),
      .MaxTrans    ( 4                              ),
      .AxiLookBits ( magia_pkg::L2_ID_W             )
    ) i_stdout_demux (
      .clk_i           ( clk_i                                             ),
      .rst_ni          ( rst_ni                                            ),
      .test_i          ( 1'b0                                              ),
      .slv_req_i       ( l2_noc_narrow_req[i]                              ),
      .slv_aw_select_i ( l2_noc_narrow_req[i].aw.addr[31:12] == StdoutPage ),
      .slv_ar_select_i ( l2_noc_narrow_req[i].ar.addr[31:12] == StdoutPage ),
      .slv_resp_o      ( l2_noc_narrow_rsp[i]                              ),
      .mst_reqs_o      ( demux_req                                         ),
      .mst_resps_i     ( demux_rsp                                         )
    );

    assign l2_narrow_data_req[i] = demux_req[0];
    assign demux_rsp[0] = l2_narrow_data_rsp[i];

    // Writes are dropped, reads return 0, all with an OKAY response
    axi_zero_mem #(
      .axi_req_t  ( magia_pkg::axi_narrow_l2_req_t ),
      .axi_resp_t ( magia_pkg::axi_narrow_l2_rsp_t ),
      .AddrWidth  ( magia_pkg::ADDR_W              ),
      .DataWidth  ( magia_pkg::DATA_W              ),
      .IdWidth    ( magia_pkg::L2_ID_W             ),
      .NumBanks   ( 1                              ),
      .BufDepth   ( 1                              )
    ) i_stdout_sink (
      .clk_i      ( clk_i        ),
      .rst_ni     ( rst_ni       ),
      .busy_o     (              ),
      .axi_req_i  ( demux_req[1] ),
      .axi_resp_o ( demux_rsp[1] )
    );
  end

`ifdef MAGIA_L2_SIM_MEM
  /*******************************************************/
  /**        L2 as axi_sim_mem (ideal, sparse)          **/
  /*******************************************************/

  localparam int unsigned TotalNumPorts = NumPorts*2; // One set of ports for the narrow channels and one for the wide channel
  localparam int unsigned AxiMaxReads   = 8;          // Number of outstanding reads

  // AXI bus narrow channel upsized
  magia_pkg::axi_wide_l2_req_t   [NumPorts-1:0] l2_upsize_data_req;
  magia_pkg::axi_wide_l2_rsp_t   [NumPorts-1:0] l2_upsize_data_rsp;

  // AXI bus total memory port transactions
  magia_pkg::axi_wide_l2_req_t   [TotalNumPorts-1:0] l2_data_req;
  magia_pkg::axi_wide_l2_rsp_t   [TotalNumPorts-1:0] l2_data_rsp;

  for (genvar i = 0; i < NumPorts; i++) begin: gen_data_converters
    axi_dw_upsizer #(
      .AxiMaxReads         ( AxiMaxReads                       ),
      .AxiSlvPortDataWidth ( magia_pkg::DATA_W                 ),
      .AxiMstPortDataWidth ( magia_pkg::WIDE_DATA_W            ),
      .AxiAddrWidth        ( magia_pkg::ADDR_W                 ),
      .AxiIdWidth          ( magia_tb_pkg::L2_ID_W             ),
      .aw_chan_t           ( magia_pkg::axi_wide_l2_aw_chan_t  ),
      .mst_w_chan_t        ( magia_pkg::axi_wide_l2_w_chan_t   ),
      .slv_w_chan_t        ( magia_pkg::axi_narrow_l2_w_chan_t ),
      .b_chan_t            ( magia_pkg::axi_wide_l2_b_chan_t   ),
      .ar_chan_t           ( magia_pkg::axi_wide_l2_ar_chan_t  ),
      .mst_r_chan_t        ( magia_pkg::axi_wide_l2_r_chan_t   ),
      .slv_r_chan_t        ( magia_pkg::axi_narrow_l2_r_chan_t ),
      .axi_mst_req_t       ( magia_pkg::axi_wide_l2_req_t      ),
      .axi_mst_resp_t      ( magia_pkg::axi_wide_l2_rsp_t      ),
      .axi_slv_req_t       ( magia_pkg::axi_narrow_l2_req_t    ),
      .axi_slv_resp_t      ( magia_pkg::axi_narrow_l2_rsp_t    )
    ) i_axi_narrow2wide (
      .clk_i      ( clk_i                 ),
      .rst_ni     ( rst_ni                ),
      .slv_req_i  ( l2_narrow_data_req[i] ),
      .slv_resp_o ( l2_narrow_data_rsp[i] ),
      .mst_req_o  ( l2_upsize_data_req[i] ),
      .mst_resp_i ( l2_upsize_data_rsp[i] )
    );

    `AXI_ASSIGN_REQ_STRUCT(l2_data_req[i], l2_upsize_data_req[i])
    `AXI_ASSIGN_REQ_STRUCT(l2_data_req[NumPorts+i], l2_wide_data_req[i])
    `AXI_ASSIGN_RESP_STRUCT(l2_upsize_data_rsp[i], l2_data_rsp[i])
    `AXI_ASSIGN_RESP_STRUCT(l2_wide_data_rsp[i], l2_data_rsp[NumPorts+i])
  end

    axi_sim_mem #(
    .AddrWidth          ( magia_pkg::ADDR_W            ),
    .DataWidth          ( magia_pkg::WIDE_DATA_W       ),
    .IdWidth            ( magia_tb_pkg::L2_ID_W        ),
    .UserWidth          ( magia_tb_pkg::L2_U_W         ),
    .NumPorts           ( TotalNumPorts                ),
    .axi_req_t          ( magia_pkg::axi_wide_l2_req_t ),
    .axi_rsp_t          ( magia_pkg::axi_wide_l2_rsp_t ),
    .WarnUninitialized  ( 1                            ),
    .ClearErrOnAccess   ( 1                            ),
    .ApplDelay          ( ApplDelay                    ),
    .AcqDelay           ( AcqDelay                     )
  ) i_l2_mem (
    .clk_i              ( clk_i       ),
    .rst_ni             ( rst_ni      ),
    .axi_req_i          ( l2_data_req ),
    .axi_rsp_o          ( l2_data_rsp ),
    .mon_w_valid_o      (             ),
    .mon_w_addr_o       (             ),
    .mon_w_data_o       (             ),
    .mon_w_id_o         (             ),
    .mon_w_user_o       (             ),
    .mon_w_beat_count_o (             ),
    .mon_w_last_o       (             ),
    .mon_r_valid_o      (             ),
    .mon_r_addr_o       (             ),
    .mon_r_data_o       (             ),
    .mon_r_id_o         (             ),
    .mon_r_user_o       (             ),
    .mon_r_beat_count_o (             ),
    .mon_r_last_o       (             )
  );

  /*******************************************************/
  /**                Testbench backdoor                 **/
  /*******************************************************/

  function automatic void l2_write8(input logic [magia_pkg::ADDR_W-1:0] addr, input logic [7:0] data);
    i_l2_mem.mem[addr] = data;
  endfunction

  function automatic logic [7:0] l2_read8(input logic [magia_pkg::ADDR_W-1:0] addr);
    return i_l2_mem.mem.exists(addr) ? i_l2_mem.mem[addr] : 8'h00;
  endfunction

  task automatic l2_preload(input string image);
    $readmemh(image, i_l2_mem.mem);
  endtask

`else
  /*******************************************************/
  /**                L2 as memory_island                **/
  /*******************************************************/

  // Bank organisation (see memory_island_core): every wide bank is NumLanes
  // narrow SRAM banks side by side. A byte offset inside the island splits as
  //   { row | wide bank | lane | byte in lane }
  localparam int unsigned NarrowDataW  = magia_pkg::DATA_W;
  localparam int unsigned WideDataW    = magia_pkg::WIDE_DATA_W;
  localparam int unsigned NumLanes     = WideDataW / NarrowDataW;
  localparam int unsigned NumWideBanks = (2**$clog2(NumPorts)) * 4;   // memory_island default for NumPorts wide ports
  localparam int unsigned WordsPerBank = L2MemSize / (NumWideBanks * (WideDataW/8));
  localparam int unsigned ByteSelW     = $clog2(NarrowDataW/8);
  localparam int unsigned LaneSelW     = $clog2(NumLanes);
  localparam int unsigned WideBankSelW = $clog2(NumWideBanks);
  localparam int unsigned RowW         = $clog2(WordsPerBank);
  localparam int unsigned L2OffW       = $clog2(L2MemSize);
  localparam int unsigned NumBanks     = NumWideBanks * NumLanes;
  localparam int unsigned NarrowIdW    = magia_pkg::L2_ID_W;
  localparam int unsigned WideIdW      = $bits(axi_wide_data_mst_id_t);

  axi_memory_island_wrap #(
    .AddrWidth        ( magia_pkg::ADDR_W                    ),
    .NarrowDataWidth  ( NarrowDataW                          ),
    .WideDataWidth    ( WideDataW                            ),
    .AxiNarrowIdWidth ( NarrowIdW                            ),
    .AxiWideIdWidth   ( WideIdW                              ),
    .axi_narrow_req_t ( magia_pkg::axi_narrow_l2_req_t       ),
    .axi_narrow_rsp_t ( magia_pkg::axi_narrow_l2_rsp_t       ),
    .axi_wide_req_t   ( axi_wide_data_mst_req_t              ),
    .axi_wide_rsp_t   ( axi_wide_data_mst_rsp_t              ),
    .NumNarrowReq     ( NumPorts                             ),
    .NumWideReq       ( NumPorts                             ),
    .WidePriorityWait ( WidePriorityWait                     ),
    .NumWideBanks     ( NumWideBanks                         ),
    .NarrowExtraBF    ( 1                                    ),
    .WordsPerBank     ( WordsPerBank                         )
  ) i_mem_island (
    .clk_i            ( clk_i              ),
    .rst_ni           ( rst_ni             ),
    .axi_narrow_req_i ( l2_narrow_data_req ),
    .axi_narrow_rsp_o ( l2_narrow_data_rsp ),
    .axi_wide_req_i   ( l2_wide_data_req   ),
    .axi_wide_rsp_o   ( l2_wide_data_rsp   )
  );

  /*******************************************************/
  /**                Testbench backdoor                 **/
  /*******************************************************/


  // Path of tc_sram number ln inside wide bank wb
  `define L2_SRAM(wb, ln) i_mem_island.i_memory_island.gen_wide_banks[wb].gen_narrow_banks[ln].i_bank.sram

  // Direct access to one tc_sram of the island
  virtual class l2_sram_t;
    pure virtual function void        write_byte(int unsigned row, int unsigned byte_idx, logic [7:0] data);
    pure virtual function logic [7:0] read_byte (int unsigned row, int unsigned byte_idx);
  endclass

  // l2_sram[i] gives access to tc_sram number i = wide_bank * NumLanes + lane
  l2_sram_t l2_sram [NumBanks];

  for (genvar wb = 0; wb < NumWideBanks; wb++) begin : gen_l2_sram_wide_bank
    for (genvar ln = 0; ln < NumLanes; ln++) begin : gen_l2_sram_lane
      localparam int unsigned Idx = wb * NumLanes + ln;

      class l2_sram_bank extends l2_sram_t;

        function new();
          l2_sram[Idx] = this;
        endfunction

        function void write_byte(int unsigned row, int unsigned byte_idx, logic [7:0] data);
          `L2_SRAM(wb, ln)[row][8*byte_idx +: 8] = data;
        endfunction

        function logic [7:0] read_byte(int unsigned row, int unsigned byte_idx);
          return `L2_SRAM(wb, ln)[row][8*byte_idx +: 8];
        endfunction
      endclass

      l2_sram_bank bank = new();
    end
  end

  // Where an L2 address lives: which tc_sram, which row, which byte of the word
  //   offset = { row | wide bank | lane | byte }
  //             [top:9]  [8:5]    [4:2]  [1:0]
  function automatic void l2_locate(input  logic [magia_pkg::ADDR_W-1:0] addr,
                                    output int unsigned bank, row, byte_idx);
    logic [L2OffW-1:0] off;
    off      = addr[L2OffW-1:0];
    byte_idx = off[ByteSelW-1:0];
    bank     = off[ByteSelW +: (LaneSelW + WideBankSelW)];   // {wide bank, lane}
    row      = off[L2OffW-1 -: RowW];
  endfunction

  function automatic void l2_write8(input logic [magia_pkg::ADDR_W-1:0] addr, input logic [7:0] data);
    int unsigned bank, row, byte_idx;
    l2_locate(addr, bank, row, byte_idx);
    l2_sram[bank].write_byte(row, byte_idx, data);
  endfunction

  function automatic logic [7:0] l2_read8(input logic [magia_pkg::ADDR_W-1:0] addr);
    int unsigned bank, row, byte_idx;
    l2_locate(addr, bank, row, byte_idx);
    return l2_sram[bank].read_byte(row, byte_idx);
  endfunction

  task automatic l2_preload(input string image);
    logic [7:0] img [logic [magia_pkg::ADDR_W-1:0]];
    $readmemh(image, img);
    foreach (img[a])
      l2_write8(a, img[a]);
  endtask

`endif

endmodule