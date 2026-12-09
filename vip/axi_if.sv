interface axi_if(input logic clk, input logic rst_n);
  logic [3:0] awid, arid, bid, rid;
  logic awvalid, awready, wvalid, wready, wlast, bvalid, bready;
  logic arvalid, arready, rvalid, rready, rlast;
  logic [31:0] awaddr, araddr, wdata, rdata;
  logic [7:0] awlen, arlen;
  logic [2:0] awsize, arsize;
  logic [1:0] awburst, arburst, bresp, rresp;
  logic [3:0] wstrb;

  // Sample at the acceptance edge. A stalled sender must hold its payload.
  aw_hold: assert property (@(posedge clk) disable iff (!rst_n)
    awvalid && !awready |=> awvalid && $stable({awid,awaddr,awlen,awsize,awburst}));
  w_hold: assert property (@(posedge clk) disable iff (!rst_n)
    wvalid && !wready |=> wvalid && $stable({wdata,wstrb,wlast}));
  b_hold: assert property (@(posedge clk) disable iff (!rst_n)
    bvalid && !bready |=> bvalid && $stable({bid,bresp}));
  ar_hold: assert property (@(posedge clk) disable iff (!rst_n)
    arvalid && !arready |=> arvalid && $stable({arid,araddr,arlen,arsize,arburst}));
  r_hold: assert property (@(posedge clk) disable iff (!rst_n)
    rvalid && !rready |=> rvalid && $stable({rid,rdata,rresp,rlast}))
    else $fatal(1,"AXI_R_HOLD: stalled read payload or VALID changed");
endinterface
