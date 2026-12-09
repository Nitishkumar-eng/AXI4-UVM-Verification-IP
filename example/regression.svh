class burst_coverage extends uvm_subscriber #(axi_item);
  `uvm_component_utils(burst_coverage)
  int unsigned hits[2][3][3];
  int unsigned reordered[2];

  function new(string name, uvm_component parent);
    super.new(name,parent);
  endfunction

  function void write(axi_item t);
    int length_bin;
    length_bin = t.beats == 1 ? 0 : (t.beats == 16 ? 2 : 1);
    hits[t.is_write][t.burst][length_bin]++;
    if (t.reordered) reordered[t.is_write]++;
  endfunction

  function void check_phase(uvm_phase phase);
    int covered;
    covered = 0;
    foreach (hits[d,b,l]) begin
      if (b == 2 && l == 0) continue;
      if (hits[d][b][l] > 0) covered++;
    end
    `uvm_info("COVERAGE",$sformatf("cross=%0d/16 reordered_reads=%0d reordered_writes=%0d",
              covered,reordered[0],reordered[1]),UVM_LOW)
    if (covered != 16 || !reordered[0] || !reordered[1])
      `uvm_error("COVERAGE","Missing legal cross bins or response reordering")
  endfunction
endclass

class burst_sequence extends uvm_sequence #(axi_item);
  `uvm_object_utils(burst_sequence)
  function new(string name="burst_sequence");
    super.new(name);
  endfunction

  function axi_item request(bit writing, int kind, int count, int addr, int id);
    axi_item t = new("burst");
    t.is_write = writing;
    t.addr = addr;
    t.id = id[3:0];
    t.burst = kind[1:0];
    t.beats = count;
    for (int i=0; i<count; i++) begin
      t.data[i] = $urandom();
      t.strb[i] = 4'hf;
    end
    return t;
  endfunction

  task round_trip(int kind, int count, int addr, int id);
    axi_item item;
    for (int writing=1; writing>=0; writing--) begin
      item = request(writing,kind,count,addr,id);
      start_item(item);
      finish_item(item);
    end
  endtask

  task body();
    axi_item pair;
    int kind, count, addr;
    // Force every legal direction x burst x length bin, then vary the layout.
    for (int b=0; b<3; b++) begin
      if (b != 2) round_trip(b,1,'h200,b);
      round_trip(b,4,'h20c,b);
      round_trip(b,16,'h23c,b);
    end
    // Legal-by-construction randomization. Leave 64 bytes in the page.
    repeat (32) begin
      kind = $urandom_range(2,0);
      if (kind == 2) count = 1 << $urandom_range(4,1);
      else count = $urandom_range(16,1);
      addr = 4*$urandom_range(1008,0);
      round_trip(kind,count,addr,$urandom_range(15,0));
    end
    for (int same_id=0; same_id<2; same_id++) begin
      for (int writing=1; writing>=0; writing--) begin
        pair = request(writing,1,1,'h300,3);
        pair.second = request(writing,1,1,'h380,same_id ? 3 : 9);
        start_item(pair);
        finish_item(pair);
      end
    end
  endtask
endclass

class burst_test extends uvm_test;
  `uvm_component_utils(burst_test)
  axi_agent manager;
  axi_slave_agent slave;
  memory_scoreboard sb;
  burst_coverage cov;

  function new(string name, uvm_component parent);
    super.new(name,parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    manager = axi_agent::type_id::create("manager",this);
    slave = axi_slave_agent::type_id::create("slave",this);
    sb = memory_scoreboard::type_id::create("sb",this);
    cov = burst_coverage::type_id::create("cov",this);
  endfunction

  function void connect_phase(uvm_phase phase);
    manager.monitor.observed.connect(sb.analysis_export);
    manager.monitor.observed.connect(cov.analysis_export);
  endfunction

  task run_phase(uvm_phase phase);
    burst_sequence seq = new();
    phase.raise_objection(this);
    seq.start(manager.sequencer);
    if (sb.reads != 44 || sb.writes != 44 || manager.monitor.peak_reads < 2 ||
        manager.monitor.peak_writes < 2 || manager.monitor.stalls == 0)
      `uvm_fatal("TRAFFIC","Missing bursts, stalls or outstanding traffic")
    `uvm_info("TRAFFIC","44 writes and 44 reads checked",UVM_LOW)
    phase.drop_objection(this);
  endtask
endclass

class dma_test extends uvm_test;
  `uvm_component_utils(dma_test)
  virtual dma_control ctrl;
  axi_slave_agent ram_agent;
  axi_monitor monitor;
  memory_scoreboard sb;

  function new(string name, uvm_component parent);
    super.new(name,parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual dma_control)::get(this,"","ctrl",ctrl))
      `uvm_fatal("CTRL","Missing DMA controls")
    ram_agent = axi_slave_agent::type_id::create("dma_ram",this);
    monitor = axi_monitor::type_id::create("dma_monitor",this);
    sb = memory_scoreboard::type_id::create("sb",this);
  endfunction

  function void connect_phase(uvm_phase phase);
    monitor.observed.connect(sb.analysis_export);
  endfunction

  task run_phase(uvm_phase phase);
    bit [1:0] finished;
    int unsigned src, dst, value;
    phase.raise_objection(this);
    for (int ch=0; ch<2; ch++) begin
      src = ch ? 'h200 : 'hff8;
      for (int i=0; i<(ch ? 17 : 11); i++) begin
        value = 32'hface0000 + src + i;
        ram_agent.mem[src+4*i] = value;
        for (int lane=0; lane<4; lane++)
          sb.shadow[src+4*i+lane] = value[8*lane+:8];
      end
    end
    do @(negedge ctrl.clk); while (!ctrl.rst_n || ctrl.ready != 3);
    ctrl.valid = 3;
    @(negedge ctrl.clk);
    ctrl.valid = 0;
    finished = 0;
    while (finished != 3) begin
      @(negedge ctrl.clk);
      if (ctrl.error || (finished & ctrl.done)) `uvm_fatal("DMA","Bad channel status")
      finished |= ctrl.done;
    end
    for (int ch=0; ch<2; ch++) begin
      src = ch ? 'h200 : 'hff8;
      dst = ch ? 'h3000 : 'h2000;
      for (int i=0; i<(ch ? 17 : 11); i++)
        if (ram_agent.mem[dst+4*i] !== 32'hface0000 + src + i)
          `uvm_fatal("DMA","Destination mismatch")
    end
    if (sb.reads != 6 || sb.writes != 6 || sb.checked_words != 28)
      `uvm_fatal("DMA","Unexpected transfer counts")
    `uvm_info("DMA","2 channels, 6 burst pairs, 28 words checked",UVM_LOW)
    phase.drop_objection(this);
  endtask
endclass
