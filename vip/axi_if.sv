interface axi_if(input logic clk, input logic rst_n);
  logic awvalid, awready, wvalid, wready, wlast, bvalid, bready;
  logic arvalid, arready, rvalid, rready, rlast;
  logic [31:0] awaddr, araddr, wdata, rdata;
  logic [7:0] awlen, arlen;
  logic [2:0] awsize, arsize;
  logic [1:0] awburst, arburst, bresp, rresp;
  logic [3:0] wstrb;

  // Sample at the acceptance edge. A stalled sender must hold its payload.
  property hold_until_ready(valid, ready, payload);
    @(posedge clk) disable iff (!rst_n)
      valid && !ready |=> valid && $stable(payload);
  endproperty
  aw_hold: assert property (hold_until_ready(awvalid, awready, {awaddr,awlen,awsize,awburst}));
  w_hold:  assert property (hold_until_ready(wvalid, wready, {wdata,wstrb,wlast}));
  b_hold:  assert property (hold_until_ready(bvalid, bready, bresp));
  ar_hold: assert property (hold_until_ready(arvalid, arready, {araddr,arlen,arsize,arburst}));
  r_hold:  assert property (hold_until_ready(rvalid, rready, {rdata,rresp,rlast}));
endinterface
