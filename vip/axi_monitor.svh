class axi_monitor extends uvm_monitor;
  `uvm_component_utils(axi_monitor)
  virtual axi_if bus;
  uvm_analysis_port #(axi_item) observed;
  axi_item wr, rd;
  int unsigned nw, nr;
  bit have_aw, have_last;

  function new(string name, uvm_component parent);
    super.new(name,parent);
    observed = new("observed",this);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual axi_if)::get(this,"","vif",bus))
      `uvm_fatal("VIF","Missing AXI interface")
  endfunction

  function void check_address(axi_item item, logic [2:0] size, logic [1:0] burst);
    if (!item.supported() || size !== 2 || burst !== 1)
      `uvm_fatal("PROFILE","Expected aligned 32-bit INCR within one 4 KiB page")
  endfunction

  task run_phase(uvm_phase phase);
    forever begin
      @(posedge bus.clk);
      if (!bus.rst_n) begin
        wr = null;
        rd = null;
        nw = 0;
        nr = 0;
        have_aw = 0;
        have_last = 0;
        continue;
      end
      // Responses must follow an earlier accepted request.
      if (bus.bvalid && !(have_aw && have_last))
        `uvm_fatal("EARLY_B","BVALID before AW and final W handshakes")
      if (bus.rvalid && rd == null)
        `uvm_fatal("EARLY_R","RVALID without a read request")
      if (bus.bvalid && bus.bready) begin
        if (bus.bresp !== 0) `uvm_error("BRESP","Expected OKAY")
        observed.write(wr);
        wr = null;
        nw = 0;
        have_aw = 0;
        have_last = 0;
      end
      if (bus.rvalid && bus.rready) begin
        if (bus.rresp !== 0) `uvm_error("RRESP","Expected OKAY")
        rd.data[nr] = bus.rdata;
        nr++;
        if (bus.rlast !== (nr == rd.beats))
          `uvm_fatal("RLAST","Read beat count disagrees with ARLEN")
        if (bus.rlast) begin
          observed.write(rd);
          rd = null;
          nr = 0;
        end
      end
      if (bus.awvalid && bus.awready) begin
        if (have_aw) `uvm_fatal("DEPTH","Multiple outstanding writes")
        if (wr == null) wr = new("write");
        wr.is_write = 1;
        wr.addr = bus.awaddr;
        wr.beats = int'(bus.awlen)+1;
        check_address(wr,bus.awsize,bus.awburst);
        have_aw = 1;
      end
      if (bus.wvalid && bus.wready) begin
        if (have_last || nw >= 16) `uvm_fatal("EXTRA_W","Unexpected write beat")
        if (wr == null) wr = new("write");
        wr.data[nw] = bus.wdata;
        wr.strb[nw] = bus.wstrb;
        nw++;
        have_last = bus.wlast;
      end
      if (have_aw && (nw > wr.beats || have_last != (nw == wr.beats)))
        `uvm_fatal("WLAST","Write beat count disagrees with AWLEN")
      if (bus.arvalid && bus.arready) begin
        if (rd != null) `uvm_fatal("DEPTH","Multiple outstanding reads")
        rd = new("read");
        rd.addr = bus.araddr;
        rd.beats = int'(bus.arlen)+1;
        check_address(rd,bus.arsize,bus.arburst);
      end
    end
  endtask

  function void check_phase(uvm_phase phase);
    if (wr != null || rd != null)
      `uvm_error("PENDING","Simulation ended with an incomplete transaction")
  endfunction
endclass
