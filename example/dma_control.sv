interface dma_control(input logic clk, input logic rst_n);
  bit [1:0] valid;
  wire [1:0] ready, done, error;
endinterface
