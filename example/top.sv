`timescale 1ns/1ps
module top;
  import uvm_pkg::*;
  import test_pkg::*;
  bit clk, rst_n;
  always #5 clk = !clk;
  axi_if bus(clk,rst_n);
  ram target(bus);
  axi_if pair_bus(clk,rst_n);
  axi_if dma_bus(clk,rst_n);
  dma_control ctrl(clk,rst_n);
  assign dma_bus.awid = 0;
  assign dma_bus.arid = 0;
  pravaha_dma #(.CHANNELS(2),.MAX_BEATS(8)) dut (
    .clk(clk), .rst_n(rst_n),
    .cmd_valid(ctrl.valid), .cmd_ready(ctrl.ready),
    .cmd_src({32'h200,32'hff8}), .cmd_dst({32'h3000,32'h2000}),
    .cmd_bytes({32'd68,32'd44}), .done(ctrl.done), .error(ctrl.error),
    .m_araddr(dma_bus.araddr),
    .m_awaddr(dma_bus.awaddr),
    .m_arlen(dma_bus.arlen),
    .m_awlen(dma_bus.awlen),
    .m_arsize(dma_bus.arsize),
    .m_awsize(dma_bus.awsize),
    .m_arburst(dma_bus.arburst),
    .m_awburst(dma_bus.awburst),
    .m_arvalid(dma_bus.arvalid),
    .m_awvalid(dma_bus.awvalid),
    .m_arready(dma_bus.arready),
    .m_awready(dma_bus.awready),
    .m_rdata(dma_bus.rdata),
    .m_rresp(dma_bus.rresp),
    .m_rlast(dma_bus.rlast),
    .m_rvalid(dma_bus.rvalid),
    .m_rready(dma_bus.rready),
    .m_wdata(dma_bus.wdata),
    .m_wstrb(dma_bus.wstrb),
    .m_wlast(dma_bus.wlast),
    .m_wvalid(dma_bus.wvalid),
    .m_wready(dma_bus.wready),
    .m_bresp(dma_bus.bresp),
    .m_bvalid(dma_bus.bvalid),
    .m_bready(dma_bus.bready)
  );

  // Capture the two paired-ID examples only. Each row is a rising-edge sample.
  bit capture_pairs;
  int unsigned cycle;
  always @(posedge clk) begin
    cycle <= cycle + 1;
    if (pair_bus.awvalid && pair_bus.awaddr == 32'h80003000) capture_pairs <= 1;
    if ($test$plusargs("pairs") && (capture_pairs ||
        (pair_bus.awvalid && pair_bus.awaddr == 32'h80003000)))
      $display("PAIR %0d %b%b%h %b%b %b%b%h %b%b%h %b%b%h",
               cycle,pair_bus.awvalid,pair_bus.awready,pair_bus.awid,
               pair_bus.wvalid,pair_bus.wready,pair_bus.bvalid,pair_bus.bready,pair_bus.bid,
               pair_bus.arvalid,pair_bus.arready,pair_bus.arid,
               pair_bus.rvalid,pair_bus.rready,pair_bus.rid);
  end

  initial begin
    repeat (4) @(posedge clk);
    @(negedge clk);
    rst_n = 1;
    #500us;
    $fatal(1,"AXI test timed out");
  end

  initial begin
    uvm_config_db#(virtual axi_if)::set(null,"uvm_test_top.agent.*","vif",bus);
    uvm_config_db#(virtual axi_if)::set(null,"uvm_test_top.manager.*","vif",pair_bus);
    uvm_config_db#(virtual axi_if)::set(null,"uvm_test_top.slave","vif",pair_bus);
    uvm_config_db#(virtual axi_if)::set(null,"uvm_test_top.dma_*","vif",dma_bus);
    uvm_config_db#(virtual dma_control)::set(null,"uvm_test_top","ctrl",ctrl);
    run_test("axi_smoke_test");
  end
endmodule
