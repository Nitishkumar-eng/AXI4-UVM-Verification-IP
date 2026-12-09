`timescale 1ns/1ps
module top;
  import uvm_pkg::*;
  import test_pkg::*;
  bit clk, rst_n;
  always #5 clk = !clk;
  axi_if bus(clk,rst_n);
  ram target(bus);

  initial begin
    repeat (4) @(posedge clk);
    @(negedge clk);
    rst_n = 1;
    #100us;
    $fatal(1,"AXI test timed out");
  end

  initial begin
    uvm_config_db#(virtual axi_if)::set(null,"uvm_test_top.agent.*","vif",bus);
    run_test("axi_smoke_test");
  end
endmodule
