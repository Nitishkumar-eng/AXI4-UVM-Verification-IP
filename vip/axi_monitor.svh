class axi_monitor extends uvm_monitor;
  `uvm_component_utils(axi_monitor)
  virtual axi_if bus;
  uvm_analysis_port #(axi_item) observed;
  axi_item addresses[$], payloads[$], responses[$], reads[$];
  axi_item partial_data;
  int unsigned peak_reads, peak_writes, stalls;
  bit [4:0] blocked, accepted;
  bit [3:0] b_types, r_types;
  bit [1:0] rd_depth, wr_depth;


  function new(string name, uvm_component parent);
    super.new(name,parent);
    observed = new("observed",this);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual axi_if)::get(this,"","vif",bus))
      `uvm_fatal("VIF","Missing AXI interface")
  endfunction

  function axi_item address(bit writing);
    axi_item item = new("observed");
    item.is_write = writing;
    item.id = writing ? bus.awid : bus.arid;
    item.addr = writing ? bus.awaddr : bus.araddr;
    item.beats = 1 + int'(writing ? bus.awlen : bus.arlen);
    item.burst = writing ? bus.awburst : bus.arburst;
    item.size = writing ? bus.awsize : bus.arsize;
    if (!item.supported())
      `uvm_fatal("PROFILE","Unsupported burst, alignment, size or 4 KiB crossing")
    return item;
  endfunction

  // Return the oldest request with the observed ID, preserving same-ID order.
  function int find_request(bit writing, logic [3:0] id);
    if (writing) begin
      foreach (responses[i]) if (responses[i].id == id) return i;
    end else begin
      foreach (reads[i]) if (reads[i].id == id) return i;
    end
    return -1;
  endfunction

  task run_phase(uvm_phase phase);
    int pos;
    axi_item item, words;
    forever begin
      @(posedge bus.clk);
      if (!bus.rst_n) begin
        addresses.delete();
        payloads.delete();
        responses.delete();
        reads.delete();
        partial_data = null;
        continue;
      end
      blocked |= {bus.awvalid && !bus.awready, bus.wvalid && !bus.wready,
                  bus.bvalid && !bus.bready, bus.arvalid && !bus.arready,
                  bus.rvalid && !bus.rready};
      accepted |= {bus.awvalid && bus.awready, bus.wvalid && bus.wready,
                   bus.bvalid && bus.bready, bus.arvalid && bus.arready,
                   bus.rvalid && bus.rready};
      if ((bus.rvalid && !bus.rready) || (bus.bvalid && !bus.bready)) stalls++;
      if (bus.bvalid) begin
        pos = find_request(1,bus.bid);
        if (pos < 0) `uvm_fatal("BID","B response without completed AW and W")
        if (bus.bready) begin
          b_types[bus.bresp] = 1;
          item = responses[pos];
          responses.delete(pos);
          item.reordered = pos != 0;
          if (bus.bresp !== 0) `uvm_error("BRESP","Expected OKAY")
          observed.write(item);
        end
      end
      if (bus.rvalid) begin
        pos = find_request(0,bus.rid);
        if (pos < 0) `uvm_fatal("RID","Read response without AR")
        if (bus.rready) begin
          r_types[bus.rresp] = 1;
          item = reads[pos];
          item.reordered |= pos != 0;
          if (bus.rresp !== 0) `uvm_error("RRESP","Expected OKAY")
          item.data[item.received] = bus.rdata;
          item.received++;
          if (bus.rlast !== (item.received == item.beats))
            `uvm_fatal("RLAST","Read beat count disagrees with ARLEN")
          if (bus.rlast) begin
            reads.delete(pos);
            observed.write(item);
          end
        end
      end
      if (bus.arvalid && bus.arready) reads.push_back(address(0));
      if (bus.awvalid && bus.awready) addresses.push_back(address(1));
      if (bus.wvalid && bus.wready) begin
        if (partial_data == null) partial_data = new("words");
        if (partial_data.received >= 256) `uvm_fatal("WLAST","Excess data")
        partial_data.data[partial_data.received] = bus.wdata;
        partial_data.strb[partial_data.received] = bus.wstrb;
        partial_data.received++;
        if (bus.wlast) begin
          payloads.push_back(partial_data);
          partial_data = null;
        end
      end
      if (addresses.size() && payloads.size()) begin
        item = addresses.pop_front();
        words = payloads.pop_front();
        if (words.received != item.beats) `uvm_fatal("WLAST","Wrong write length")
        for (int i=0; i<item.beats; i++)
          if ((words.strb[i] & ~item.lanes(i)) !== 4'b0)
            `uvm_fatal("WSTRB","Strobe outside the permitted transfer lanes")
        item.data = words.data;
        item.strb = words.strb;
        responses.push_back(item);
      end
      if (partial_data != null && addresses.size() > 0) begin
        if (partial_data.received >= addresses[0].beats)
          `uvm_fatal("WLAST","Missing final write marker")
      end
      case (reads.size())
        1: rd_depth[0] = 1;
        2: rd_depth[1] = 1;
        default: ;
      endcase
      case (addresses.size() + responses.size())
        1: wr_depth[0] = 1;
        2: wr_depth[1] = 1;
        default: ;
      endcase
      if (reads.size() > peak_reads) peak_reads = reads.size();
      if (responses.size() > peak_writes) peak_writes = responses.size();
    end
  endtask

  function void check_phase(uvm_phase phase);
    `uvm_info("BUS_BINS",$sformatf("accepted=%05b blocked=%05b rd_depth=%02b wr_depth=%02b B=%04b R=%04b",
              accepted,blocked,rd_depth,wr_depth,b_types,r_types),UVM_LOW)
    if (addresses.size() || payloads.size() || responses.size() ||
        reads.size() || partial_data != null)
      `uvm_error("PENDING","Incomplete AXI transaction")
  endfunction
endclass
