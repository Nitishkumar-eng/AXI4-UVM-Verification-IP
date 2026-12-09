class axi_monitor extends uvm_monitor;
  `uvm_component_utils(axi_monitor)
  virtual axi_if bus;
  uvm_analysis_port #(axi_item) observed;
  axi_item addresses[$], payloads[$], responses[$], reads[$];
  axi_item partial_data;
  int unsigned peak_reads, peak_writes, stalls;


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
    if (!item.supported() || (writing ? bus.awsize : bus.arsize) !== 3'd2)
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
      if ((bus.rvalid && !bus.rready) || (bus.bvalid && !bus.bready)) stalls++;
      if (bus.bvalid) begin
        pos = find_request(1,bus.bid);
        if (pos < 0) `uvm_fatal("BID","B response without completed AW and W")
        if (bus.bready) begin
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
        if (partial_data.received >= 16) `uvm_fatal("WLAST","Excess data")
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
        item.data = words.data;
        item.strb = words.strb;
        responses.push_back(item);
      end
      if (partial_data != null && addresses.size() > 0) begin
        if (partial_data.received >= addresses[0].beats)
          `uvm_fatal("WLAST","Missing final write marker")
      end
      if (reads.size() > peak_reads) peak_reads = reads.size();
      if (responses.size() > peak_writes) peak_writes = responses.size();
    end
  endtask

  function void check_phase(uvm_phase phase);
    if (addresses.size() || payloads.size() || responses.size() ||
        reads.size() || partial_data != null)
      `uvm_error("PENDING","Incomplete AXI transaction")
  endfunction
endclass
