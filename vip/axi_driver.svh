class axi_driver extends uvm_driver #(axi_item);
  `uvm_component_utils(axi_driver)
  virtual axi_if bus;

  function new(string name, uvm_component parent);
    super.new(name,parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual axi_if)::get(this,"","vif",bus))
      `uvm_fatal("VIF","Missing AXI interface")
  endfunction

  // Drive at falling edges. Sample every handshake on a rising edge.
  task send_write(axi_item item);
    fork
      begin
        bus.awid = item.id;
        bus.awsize = item.size;
        bus.awburst = item.burst;
        bus.awaddr = item.addr;
        bus.awlen = 8'(item.beats-1);
        bus.awvalid = 1;
        do @(posedge bus.clk); while (!bus.awready);
        @(negedge bus.clk);
        bus.awvalid = 0;
      end
      begin
        for (int i=0; i<item.beats; i++) begin
          bus.wvalid = 1;
          bus.wdata = item.data[i];
          bus.wstrb = item.strb[i];
          bus.wlast = i == item.beats-1;
          do @(posedge bus.clk); while (!bus.wready);
          @(negedge bus.clk);
        end
        bus.wvalid = 0;
      end
    join
  endtask

  task send_read(axi_item item);
    bus.arid = item.id;
    bus.arsize = item.size;
    bus.arburst = item.burst;
    bus.araddr = item.addr;
    bus.arlen = 8'(item.beats-1);
    bus.arvalid = 1;
    do @(posedge bus.clk); while (!bus.arready);
    @(negedge bus.clk);
    bus.arvalid = 0;
  endtask

  task collect(axi_item first, axi_item second);
    axi_item current;
    int unsigned left;
    bit first_done;
    left = second == null ? 1 : 2;
    first_done = 0;
    while (left != 0) begin
      @(negedge bus.clk);
      if (first.is_write) begin
        do @(posedge bus.clk); while (!bus.bvalid);
        @(negedge bus.clk);
        bus.bready = 1;
        do @(posedge bus.clk); while (!bus.bvalid);
        if (!first_done && bus.bid == first.id) first_done = 1;
        left--;
        @(negedge bus.clk);
        bus.bready = 0;
      end else begin
        bus.rready = 1;
        do @(posedge bus.clk); while (!bus.rvalid);
        current = first;
        if (first_done || bus.rid != first.id) current = second;
        if (current == null) `uvm_fatal("RID","Unexpected response ID")
        if (current.received >= current.beats) `uvm_fatal("RLAST","Excess read beat")
        current.data[current.received] = bus.rdata;
        current.received++;
        if (bus.rlast) begin
          if (current == first) first_done = 1;
          left--;
        end
        @(negedge bus.clk);
        bus.rready = 0;
      end
    end
  endtask

  task run_phase(uvm_phase phase);
    bus.awvalid = 0;
    bus.wvalid = 0;
    bus.bready = 0;
    bus.arvalid = 0;
    bus.rready = 0;
    bus.awsize = 2;
    bus.arsize = 2;
    bus.awburst = 1;
    bus.arburst = 1;
    forever begin
      seq_item_port.get_next_item(req);
      if (!req.supported())
        `uvm_fatal("PROFILE","Request outside the supported AXI profile")
      do @(negedge bus.clk); while (!bus.rst_n);
      req.received = 0;
      if (req.second != null) begin
        if (!req.second.supported() || req.second.is_write != req.is_write)
          `uvm_fatal("PAIR","Expected two legal requests in the same direction")
        req.second.received = 0;
      end
      fork
        begin
          if (req.is_write) send_write(req);
          else send_read(req);
          if (req.second != null) begin
            if (req.is_write) send_write(req.second);
            else send_read(req.second);
          end
        end
        collect(req,req.second);
      join
      seq_item_port.item_done();
    end
  endtask
endclass
