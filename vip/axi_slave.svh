// Active memory subordinate. AW precedes W acceptance. B and R are independent.
class axi_slave_agent extends uvm_agent;
  `uvm_component_utils(axi_slave_agent)
  virtual axi_if bus;
  logic [31:0] mem[bit [31:0]];
  axi_item writes[$], pending_b[$], pending_r[$];
  axi_item active_r;
  int unsigned age_b, age_r, cycle;

  function new(string name, uvm_component parent);
    super.new(name,parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual axi_if)::get(this,"","vif",bus))
      `uvm_fatal("VIF","Missing slave interface")
  endfunction

  function axi_item capture(bit writing);
    axi_item t = new("request");
    t.addr = writing ? bus.awaddr : bus.araddr;
    t.id = writing ? bus.awid : bus.arid;
    t.burst = writing ? bus.awburst : bus.arburst;
    t.beats = int'(writing ? bus.awlen : bus.arlen) + 1;
    t.size = writing ? bus.awsize : bus.arsize;
    if (!t.supported())
      `uvm_fatal("PROFILE","Unsupported request to RAM")
    return t;
  endfunction

  function void sample_requests();
    axi_item t;
    bit [31:0] addr;
    logic [31:0] word;
    if (bus.awvalid && bus.awready) writes.push_back(capture(1));
    if (bus.arvalid && bus.arready) pending_r.push_back(capture(0));
    if (bus.wvalid && bus.wready) begin
      t = writes[0];
      addr = t.address_at(t.received) & 32'hfffffffc;
      word = mem.exists(addr) ? mem[addr] : 0;
      for (int lane=0; lane<4; lane++)
        if (bus.wstrb[lane]) word[lane*8+:8] = bus.wdata[lane*8+:8];
      mem[addr] = word;
      t.received++;
      if (bus.wlast !== (t.received == t.beats))
        `uvm_fatal("WLAST","Write length mismatch")
      if (bus.wlast) pending_b.push_back(writes.pop_front());
    end
  endfunction

  // Give a second ID a bounded opportunity to finish first. With one
  // pending entry the timeout guarantees progress for serial clients.
  function void drive_responses();
    int pos;
    bit [31:0] addr;
    if (!bus.bvalid && pending_b.size() > 0) begin
      age_b++;
      if (pending_b.size() > 1 || age_b >= 6) begin
        pos = 0;
        if (pending_b.size() > 1 && pending_b[0].id != pending_b[1].id) pos = 1;
        bus.bid = pending_b[pos].id;
        pending_b.delete(pos);
        bus.bvalid = 1;
        age_b = 0;
      end
    end
    if (active_r == null && pending_r.size() > 0) begin
      age_r++;
      if (pending_r.size() > 1 || age_r >= 6) begin
        pos = 0;
        if (pending_r.size() > 1 && pending_r[0].id != pending_r[1].id) pos = 1;
        active_r = pending_r[pos];
        pending_r.delete(pos);
        age_r = 0;
      end
    end
    if (!bus.rvalid && active_r != null) begin
      addr = active_r.address_at(active_r.received) & 32'hfffffffc;
      bus.rvalid = 1;
      bus.rid = active_r.id;
      bus.rdata = mem.exists(addr) ? mem[addr] : 0;
      bus.rlast = active_r.received+1 == active_r.beats;
    end
  endfunction

  task run_phase(uvm_phase phase);
    bit took_r, took_b;
    if (get_is_active() == UVM_PASSIVE) return;
    bus.rresp = 0;
    bus.bresp = 0;
    bus.awready = 0;
    bus.arready = 0;
    bus.wready = 0;
    bus.rvalid = 0;
    bus.bvalid = 0;
    forever begin
      @(posedge bus.clk);
      took_r = bus.rvalid && bus.rready;
      took_b = bus.bvalid && bus.bready;
      if (bus.rst_n) sample_requests();
      @(negedge bus.clk);
      if (!bus.rst_n) begin
        writes.delete();
        pending_b.delete();
        pending_r.delete();
        active_r = null;
        age_b = 0;
        age_r = 0;
        bus.rvalid = 0;
        bus.bvalid = 0;
        bus.awready = 0;
        bus.arready = 0;
        bus.wready = 0;
      end else begin
        cycle++;
        if (took_b) bus.bvalid = 0;
        if (took_r) begin
          active_r.received++;
          if (bus.rlast) active_r = null;
          bus.rvalid = 0;
        end
        bus.awready = cycle%3 != 0;
        bus.arready = cycle%4 != 0;
        bus.wready = writes.size() != 0 && cycle%5 != 0;
        drive_responses();
      end
    end
  endtask
endclass
