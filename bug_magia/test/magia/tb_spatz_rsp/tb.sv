// Real reqrsp_demux of spatz_cc (RespDepth 4) in front of the OBI converters
// Port 1 is a slow L1 (contended bank), port 0 goes to an OBI slave that answers one cycle after the grant
module tb;
  import magia_tile_pkg::*;

  logic clk = 0, rst_n = 0;
  always #5 clk = ~clk;

  // 64-bit port types: those of the package are 32-bit when RVD is off
  typedef struct packed {
    logic [31:0] addr; logic write; reqrsp_pkg::amo_op_e amo; logic [63:0] data; logic [7:0] strb; reqrsp_pkg::size_t size;
  } q64_t;
  typedef struct packed {q64_t q; logic q_valid; logic p_ready;} spatz_reqrsp64_t_req;
  typedef struct packed {logic [63:0] data; logic error;} p64_t;
  typedef struct packed {p64_t p; logic p_valid; logic q_ready;} spatz_reqrsp64_t_rsp;

  tb_chain #(.Rvd(1'b0), .req_t(spatz_reqrsp_req_t),   .rsp_t(spatz_reqrsp_rsp_t))   i_32 (.clk, .rst_n);
  tb_chain #(.Rvd(1'b1), .req_t(spatz_reqrsp64_t_req), .rsp_t(spatz_reqrsp64_t_rsp)) i_64 (.clk, .rst_n);

  initial begin
    repeat (4) @(posedge clk);
    rst_n = 1;
    wait (i_32.done && i_64.done);
    if (i_32.errors + i_64.errors == 0) $display("PASS");
    else $display("FAIL: 32-bit %0d errors, 64-bit %0d errors", i_32.errors, i_64.errors);
    $finish;
  end
endmodule

module tb_chain #(
  parameter bit  Rvd   = 1'b0,
  parameter type req_t = logic,
  parameter type rsp_t = logic
) (
  input logic clk, rst_n
);
  import magia_tile_pkg::*;
  localparam int unsigned N = 400;

  req_t slv_req; rsp_t slv_rsp;
  req_t [1:0] mst_req; rsp_t [1:0] mst_rsp;
  core_obi_data_req_t obi_req;
  core_obi_data_rsp_t obi_rsp;
  bit done = 0;
  int unsigned errors = 0;

  reqrsp_demux #(.NrPorts(2), .req_t(req_t), .rsp_t(rsp_t), .RespDepth(4)) i_demux (
    .clk_i(clk), .rst_ni(rst_n), .slv_select_i(slv_req.q.addr[31]),
    .slv_req_i(slv_req), .slv_rsp_o(slv_rsp), .mst_req_o(mst_req), .mst_rsp_i(mst_rsp));

  if (Rvd) begin : gen_64
    reqrsp64_to_obi32 #(.reqrsp_req_t(req_t), .reqrsp_rsp_t(rsp_t), .ObiCfg(obi_amo_cfg)) i_dut (
      .clk_i(clk), .rst_ni(rst_n), .reqrsp_req_i(mst_req[0]), .reqrsp_rsp_o(mst_rsp[0]),
      .obi_req_o(obi_req), .obi_rsp_i(obi_rsp));
  end else begin : gen_32
    reqrsp2obi #(.ObiCfg(obi_amo_cfg)) i_dut (
      .clk_i(clk), .rst_ni(rst_n), .reqrsp_req_i(mst_req[0]), .reqrsp_rsp_o(mst_rsp[0]),
      .obi_req_o(obi_req), .obi_rsp_i(obi_rsp));
  end

  // OBI slave: always grants, answers the cycle after with a function of the address
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) obi_rsp.rvalid <= 1'b0;
    else        obi_rsp.rvalid <= obi_req.req;
    obi_rsp.r         <= '0;
    obi_rsp.r.rdata   <= obi_req.a.addr ^ 32'h5a5a_0000;
  end
  assign obi_rsp.gnt = 1'b1;

  // L1 port: buffered responses after a random wait, so nothing is lost here
  logic [31:0] l1_q[$];
  int unsigned l1_wait = 0;
  always_ff @(posedge clk) begin
    if (rst_n && mst_req[1].q_valid && mst_rsp[1].q_ready) l1_q.push_back(mst_req[1].q.addr);
    if (mst_rsp[1].p_valid && mst_req[1].p_ready) begin
      void'(l1_q.pop_front());
      l1_wait <= $urandom_range(6);
      mst_rsp[1].p_valid <= 1'b0;
    end else if (l1_q.size() != 0 && l1_wait == 0) begin
      mst_rsp[1].p_valid <= 1'b1;
      mst_rsp[1].p.data  <= $bits(slv_rsp.p.data)'(place(l1_q[0]));
      mst_rsp[1].p.error <= 1'b0;
    end else if (l1_wait != 0) l1_wait <= l1_wait - 1;
    if (!rst_n) mst_rsp[1].p_valid <= 1'b0;
  end
  assign mst_rsp[1].q_ready = 1'b1;

  // The 64-bit port expects the word on the half its address selects
  function automatic logic [63:0] place(logic [31:0] addr);
    logic [31:0] w = addr ^ 32'h5a5a_0000;
    return (Rvd && addr[2]) ? {w, 32'h0} : {32'h0, w};
  endfunction

  logic [31:0] exp_q[$];
  int unsigned got = 0, idle = 0;

  // Core side: random accesses, p_ready low now and then as when an ALU result takes the write port
  int unsigned  sent, gap;
  logic         q_valid, p_ready;
  logic [31:0]  q_addr;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      sent    <= 0;
      gap     <= 0;
      q_valid <= 1'b0;
      p_ready <= 1'b0;
      q_addr  <= '0;
    end else begin
      p_ready <= ($urandom_range(3) != 0);
      gap     <= (gap == 0) ? (($urandom_range(3) == 0) ? $urandom_range(5) : 0) : gap - 1;
      if (q_valid && slv_rsp.q_ready) begin
        exp_q.push_back(q_addr);
        sent <= sent + 1;
      end
      if (!q_valid || slv_rsp.q_ready) begin
        q_valid <= (gap == 0) && (sent + 32'(q_valid) < N);
        q_addr  <= {1'($urandom), 19'h0, 10'(sent + 32'(q_valid)), 2'b00};
      end
    end
  end

  always_comb begin
    slv_req         = '0;
    slv_req.q.addr  = q_addr;
    slv_req.q.strb  = '1;
    if (Rvd) slv_req.q.strb = $bits(slv_req.q.strb)'(q_addr[2] ? 8'hf0 : 8'h0f);
    slv_req.q_valid = q_valid;
    slv_req.p_ready = p_ready;
  end

  always @(posedge clk) if (rst_n && !done) begin
    idle <= idle + 1;
    if (slv_rsp.p_valid && slv_req.p_ready) begin
      idle <= 0;
      got  <= got + 1;
      if (exp_q.size() == 0) errors++;
      else begin
        automatic logic [31:0] a = exp_q.pop_front();
        if (64'(slv_rsp.p.data) != place(a)) begin
          errors++;
          if (errors < 4) $display("%m: addr %h got %h expected %h", a, slv_rsp.p.data, place(a));
        end
      end
      if (got == N - 1) done <= 1;
    end
    if (idle == 200) begin
      $display("%m: hang after %0d of %0d responses", got, N);
      errors++;
      done <= 1;
    end
  end
endmodule
