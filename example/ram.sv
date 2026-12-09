// Example target for legal full-width INCR traffic in the first 4 KiB.
module ram(axi_if bus);
  logic [31:0] mem[0:1023];
  logic [9:0] write_index, read_index;
  logic [7:0] write_left, read_left;
  bit writing, corrupt;
  logic [3:0] tick;
  initial corrupt = $test$plusargs("corrupt");

  assign bus.awready = bus.rst_n && !writing && !bus.bvalid && tick[0];
  assign bus.wready = writing && tick[1];
  assign bus.arready = bus.rst_n && !bus.rvalid && tick[0];
  assign bus.bid = 0;
  assign bus.rid = 0;
  assign bus.bresp = 0;
  assign bus.rresp = 0;
  assign bus.rlast = read_left == 0;
  assign bus.rdata = mem[read_index] ^ {31'b0,corrupt};

  always @(posedge bus.clk) begin
    if (!bus.rst_n) begin
      tick <= 0;
      writing <= 0;
      bus.bvalid <= 0;
      bus.rvalid <= 0;
    end else begin
      tick <= tick + 1'b1;
      if (bus.awvalid && bus.awready) begin
        writing <= 1;
        write_index <= bus.awaddr[11:2];
        write_left <= bus.awlen;
      end
      if (bus.wvalid && bus.wready) begin
        for (int lane=0; lane<4; lane++)
          if (bus.wstrb[lane])
            mem[write_index][8*lane+:8] <= bus.wdata[8*lane+:8];
        write_index <= write_index + 1'b1;
        write_left <= write_left - 1'b1;
        if (write_left == 0) begin
          writing <= 0;
          bus.bvalid <= 1;
        end
      end
      if (bus.bvalid && bus.bready) bus.bvalid <= 0;
      if (bus.arvalid && bus.arready) begin
        read_index <= bus.araddr[11:2];
        read_left <= bus.arlen;
        bus.rvalid <= 1;
      end
      if (bus.rvalid && bus.rready) begin
        if (bus.rlast) bus.rvalid <= 0;
        else begin
          read_left <= read_left - 1'b1;
          read_index <= read_index + 1'b1;
        end
      end
    end
  end
endmodule
