// Random legal barriers on the FractalSync tree of the mesh, more barriers open at the same time.
// Every tile sends one request and waits for its wake, as obi_slave_fsync does. A barrier is (net, level, id, participants):
// two open barriers never share net, level and id inside the same subtree.
module tb;
  import `TREE_PKG::*;
  parameter int unsigned N = 4;
  localparam int unsigned NT  = N*N;
  localparam int unsigned LVL = 2*$clog2(N);

  logic clk = 0, rst_n = 0;
  always #5 clk = ~clk;

  fsync_in_req_t  h_req[NT][1], v_req[NT][1];
  fsync_rsp_t     h_rsp[NT][1], v_rsp[NT][1];
  fsync_nbr_req_t hn_req[NT], vn_req[NT];
  fsync_nbr_rsp_t hn_rsp[NT], vn_rsp[NT];
  fsync_out_req_t h_out[1][1], v_out[1][1];
  fsync_rsp_t     h_in[1][1], v_in[1][1];

  `TREE i_dut (
    .clk_i (clk), .rst_ni (rst_n),
    .h_1d_fsync_req_i (h_req), .h_1d_fsync_rsp_o (h_rsp), .v_1d_fsync_req_i (v_req), .v_1d_fsync_rsp_o (v_rsp),
    .h_nbr_fsycn_req_i (hn_req), .h_nbr_fsycn_rsp_o (hn_rsp), .v_nbr_fsycn_req_i (vn_req), .v_nbr_fsycn_rsp_o (vn_rsp),
    .h_2d_fsync_req_o (h_out), .h_2d_fsync_rsp_i (h_in), .v_2d_fsync_req_o (v_out), .v_2d_fsync_rsp_i (v_in)
  );
  initial begin h_in = '{default: '0}; v_in = '{default: '0}; hn_req = '{default: '0}; vn_req = '{default: '0}; end

  // Barriers, one slot for each tile that could start one
  typedef struct {
    bit open; bit dir; int lvl; int id; int aggr; int sub; int left_req; int left_wake;
  } bar_t;
  bar_t bar[NT];
  int   tile_bar[NT];     // -1 idle
  int   tile_dly[NT];     // Cycles to the request
  bit   tile_sent[NT];
  int   tile_cool[NT];
  int   tile_wait[NT];
  int   sel[$];
  int   errs = 0, n_done = 0, n_open = 0, cyc = 0;
  int   same_id_lvl = 1;  // 1: barriers of different levels may share the id
  int   maxid;
  int   nbar;
  int   dly_max;
  string mode;

  // Position in the binary tree of a net: bit 0 is the child of the level 1 node
  function automatic int pos2tile(bit dir, int p);
    int x = 0, y = 0;
    for (int b = 0; b < LVL; b++) begin
      int c;
      c = (p >> b) & 1;
      if ((b % 2 == 0) ^ dir) x |= c << (b/2); else y |= c << (b/2);
    end
    return y*N + x;
  endfunction

  function automatic void pick(bit dir, int l, int p, int aggr);
    if (l == 0) sel.push_back(pos2tile(dir, p));
    else if ((aggr >> (l-1)) & 1) begin pick(dir, l-1, p*2, aggr); pick(dir, l-1, p*2+1, aggr); end
    else pick(dir, l-1, p*2 + $urandom_range(1), aggr);
  endfunction

  function automatic int n_ids(int l);
    return 1 << (2*((l-1)/2));  // 1, 1, 4, 4, 16, 16: size of the table of each level
  endfunction

  task automatic try_open();
    bit dir; int l, id, aggr, sub, slot; bit ok;
    dir  = $urandom_range(1);
    l    = $urandom_range(LVL, 1);
    id   = $urandom_range(n_ids(l) - 1);
    aggr = (1 << (l-1)) | ($urandom & ((1 << (l-1)) - 1));
    if ($urandom_range(2) == 0) aggr = 1 << (l-1);
    sub  = $urandom_range((1 << (LVL-l)) - 1);
    ok = 1; slot = -1;
    for (int b = 0; b < NT; b++) begin
      if (!bar[b].open) slot = b;
      else if (bar[b].dir == dir && bar[b].id == id) begin
        if (bar[b].lvl == l && bar[b].sub == sub) ok = 0;
        // One subtree contains the other
        if (!same_id_lvl && bar[b].lvl != l) begin
          int hi, a, c;
          hi = bar[b].lvl > l ? bar[b].lvl : l;
          a = bar[b].sub >> (hi - bar[b].lvl); c = sub >> (hi - l);
          if (a == c) ok = 0;
        end
      end
    end
    if (!ok || slot < 0) return;
    sel.delete();
    pick(dir, l, sub, aggr);
    foreach (sel[i]) if (tile_bar[sel[i]] >= 0 || tile_cool[sel[i]] > 0) ok = 0;
    if (!ok) return;
    bar[slot] = '{1, dir, l, id, aggr, sub, sel.size(), sel.size()};
    n_open++;
    foreach (sel[i]) begin
      tile_bar[sel[i]] = slot; tile_dly[sel[i]] = $urandom_range(dly_max); tile_sent[sel[i]] = 0; tile_wait[sel[i]] = 0;
    end
  endtask

  task automatic fail(string s);
    errs++;
    if (errs <= 5) $display("ERROR cycle %0d: %s", cyc, s);
  endtask

  // All tiles run the same random program of fsync_mm_api.h calls, each at its own pace
  localparam int unsigned ROUNDS = 3000;
  int prog[ROUNDS];           // 0 rows, 1 columns, 2 global, 3 edges of the horizontal ring, 4 of the vertical ring
  int arrived[ROUNDS][N];
  function automatic int grp(int k, int t);
    if (k == 2) return 0;
    return (k == 0 || k == 3) ? t/N : t%N;
  endfunction
  function automatic bit takes_part(int k, int t);
    int c;
    c = (k == 3) ? t%N : t/N;
    return k < 3 || c == 0 || c == N-1;
  endfunction
  task automatic run_api();
    int  rnd[NT], dly[NT];
    bit  sent[NT];
    int  quiet = 0, left = NT;
    foreach (prog[r]) prog[r] = $urandom_range(4);
    // A ring has the id of its row or column, and its inner tiles go on alone: a global barrier must follow it
    if (mode == "api") foreach (prog[r]) if (r > 0 && prog[r-1] > 2) prog[r] = 2;
    foreach (rnd[t]) begin rnd[t] = 0; sent[t] = 0; dly[t] = 5; end
    foreach (arrived[r,g]) arrived[r][g] = 0;
    while (left > 0 && errs == 0) begin
      @(negedge clk); cyc++; quiet++;
      foreach (rnd[t]) if (h_rsp[t][0].wake | v_rsp[t][0].wake) begin
        int k, need;
        quiet = 0;
        if (!sent[t]) begin fail($sformatf("wake at tile %0d, which waits for nothing", t)); continue; end
        k = prog[rnd[t]];
        need = k == 2 ? NT : k > 2 ? 2 : N;
        if (arrived[rnd[t]][grp(k, t)] != need) fail($sformatf("tile %0d leaves round %0d (kind %0d) with %0d of %0d arrived", t, rnd[t], k, arrived[rnd[t]][grp(k, t)], need));
        if ((h_rsp[t][0].wake & h_rsp[t][0].error) | (v_rsp[t][0].wake & v_rsp[t][0].error)) fail("error with the wake");
        sent[t] = 0; rnd[t]++; n_done++;
        dly[t] = 3 + ($urandom_range(1) ? 0 : $urandom_range(20));
        if (rnd[t] == ROUNDS) left--;
      end
      h_req = '{default: '0}; v_req = '{default: '0};
      foreach (rnd[t]) if (rnd[t] < ROUNDS && !sent[t]) begin
        int k, id, aggr, y, x;
        while (rnd[t] < ROUNDS && !takes_part(prog[rnd[t]], t)) begin rnd[t]++; if (rnd[t] == ROUNDS) left--; end
        if (rnd[t] == ROUNDS) continue;
        if (dly[t] > 0) begin dly[t]--; continue; end
        k = prog[rnd[t]]; x = t%N; y = t/N;
        case (k)
          0:       id = 2*(y % (N/2));
          1:       id = 2*(x % (N/2)) + 1;
          3:       id = 2*(y % (N/2) + (mode == "ring_own_id" ? N/2 : 0));
          4:       id = 2*(x % (N/2) + (mode == "ring_own_id" ? N/2 : 0)) + 1;
          default: id = -1;
        endcase
        aggr = k == 2 ? (1 << LVL) - 1 : k > 2 ? 1 << (LVL-2) : 32'h155 & ((1 << (LVL-1)) - 1);
        sent[t] = 1; arrived[rnd[t]][grp(k, t)]++; quiet = 0;
        if (id & 1) v_req[t][0] = '{sync: 1'b1, sig: '{aggr: aggr, id: id}};
        else        h_req[t][0] = '{sync: 1'b1, sig: '{aggr: aggr, id: id}};
      end
      if (quiet > 1000) fail("no progress in 1000 cycles");
    end
  endtask

  initial begin
    if (!$value$plusargs("mode=%s", mode)) mode = "all";
    if (mode == "uniq") same_id_lvl = 0;
    foreach (tile_bar[t]) begin tile_bar[t] = -1; tile_cool[t] = 0; end
    h_req = '{default: '0}; v_req = '{default: '0};
    repeat (5) @(negedge clk); rst_n = 1;
    if (mode inside {"api", "ring", "ring_own_id"}) run_api();
    else for (cyc = 0; cyc < 60000 && errs == 0; cyc++) begin
      @(negedge clk);
      if (cyc % 500 == 0) dly_max = (cyc % 1000) ? 0 : $urandom_range(20);
      foreach (tile_bar[t]) begin
        bit w, e, dirw; int b;
        b = tile_bar[t];
        w = h_rsp[t][0].wake | v_rsp[t][0].wake;
        e = h_rsp[t][0].error & h_rsp[t][0].wake | v_rsp[t][0].error & v_rsp[t][0].wake;
        if (tile_cool[t] > 0) tile_cool[t]--;
        if (w) begin
          if (b < 0 || !tile_sent[t]) fail($sformatf("wake at tile %0d, which waits for nothing", t));
          else begin
            dirw = v_rsp[t][0].wake;
            if (bar[b].left_req != 0)
              fail($sformatf("tile %0d leaves barrier net %0d level %0d id %0d aggr %b before %0d participants arrived",
                             t, bar[b].dir, bar[b].lvl, bar[b].id, bar[b].aggr, bar[b].left_req));
            if (dirw != bar[b].dir) fail("wake from the other net");
            if (e) fail($sformatf("error with the wake at tile %0d level %0d id %0d", t, bar[b].lvl, bar[b].id));
            bar[b].left_wake--;
            if (bar[b].left_wake == 0) begin bar[b].open = 0; n_done++; end
            tile_bar[t] = -1; tile_cool[t] = 4;
          end
        end else if (b >= 0 && tile_sent[t] && bar[b].left_req == 0) begin
          tile_wait[t]++;
          if (tile_wait[t] == 300)
            fail($sformatf("tile %0d hangs in barrier net %0d level %0d id %0d aggr %b: all arrived, no wake",
                           t, bar[b].dir, bar[b].lvl, bar[b].id, bar[b].aggr));
        end
      end
      h_req = '{default: '0}; v_req = '{default: '0};
      repeat (NT) try_open();
      foreach (tile_bar[t]) if (tile_bar[t] >= 0 && !tile_sent[t]) begin
        if (tile_dly[t] == 0) begin
          bar_t br;
          br = bar[tile_bar[t]];
          tile_sent[t] = 1; bar[tile_bar[t]].left_req--;
          if (br.dir) v_req[t][0] = '{sync: 1'b1, sig: '{aggr: br.aggr, id: {br.id, 1'b1}}};
          else        h_req[t][0] = '{sync: 1'b1, sig: '{aggr: br.aggr, id: {br.id, 1'b0}}};
        end else tile_dly[t]--;
      end
    end
    $display("%0dx%0d mode %s: %0d barriers completed in %0d cycles", N, N, mode, n_done, cyc);
    if (errs == 0 && n_done > 100) $display("PASS"); else $display("FAIL");
    $finish;
  end
endmodule
