package test_pkg;
  import uvm_pkg::*;
  import axi_pkg::*;
  `include "uvm_macros.svh"

  class memory_scoreboard extends uvm_subscriber #(axi_item);
    `uvm_component_utils(memory_scoreboard)
    logic [7:0] shadow[int unsigned];
    int unsigned reads, writes, checked_words, partial_writes;

    function new(string name, uvm_component parent);
      super.new(name,parent);
    endfunction

    function void write(axi_item t);
      int unsigned addr, width, base, first_byte, last_byte, span;
      width = 1 << t.size;
      span = width*t.beats;
      base = (t.addr/width)*width;
      if (t.is_write) writes++;
      else reads++;
      for (int i=0; i<t.beats; i++) begin
        if (!t.is_write) checked_words++;
        else if (t.strb[i] != 4'hf) partial_writes++;
        // Derive the byte window independently of the VIP's bit masks.
        first_byte = base + i*width;
        if (t.burst == 0) first_byte = base;
        if (t.burst == 2 && first_byte/span != base/span) first_byte -= span;
        last_byte = first_byte + (width-1);
        if (i == 0) first_byte = t.addr;
        for (int lane=0; lane<4; lane++) begin
          addr = (first_byte/4)*4 + lane;
          if (addr < first_byte || addr > last_byte) begin
            if (t.is_write && t.strb[i][lane]) `uvm_error("LANE","Inactive byte enabled")
            continue;
          end
          if (t.is_write) begin
            if (t.strb[i][lane]) shadow[addr] = t.data[i][8*lane+:8];
          end else if (!shadow.exists(addr)) begin
            `uvm_error("UNWRITTEN",$sformatf("Uninitialized byte at %08h",addr))
          end else if (shadow[addr] !== t.data[i][8*lane+:8]) begin
            `uvm_error("DATA_MISMATCH",$sformatf("addr=%08h expected=%02h actual=%02h",
                       addr,shadow[addr],t.data[i][8*lane+:8]))
          end
        end
      end
    endfunction
  endclass

  class smoke_sequence extends uvm_sequence #(axi_item);
    `uvm_object_utils(smoke_sequence)
    function new(string name="smoke_sequence");
      super.new(name);
    endfunction

    task transfer(bit is_write, bit [31:0] addr, int unsigned beats, bit [3:0] mask);
      axi_item item = axi_item::type_id::create("item");
      start_item(item);
      item.is_write = is_write;
      item.addr = addr;
      item.beats = beats;
      for (int i=0; i<beats; i++) begin
        item.data[i] = (mask == 4'hf ? 32'h1234abcd : 32'hedcb5432) ^ (i*32'h01010101);
        item.strb[i] = mask;
      end
      finish_item(item);
    endtask

    task body();
      transfer(1,'h40,1,4'hf);
      transfer(0,'h40,1,0);
      transfer(1,'h40,1,4'b0101);
      transfer(0,'h40,1,0);
      transfer(1,'h100,4,4'hf);
      transfer(0,'h100,4,0);
      transfer(1,'hfc0,16,4'hf);
      transfer(0,'hfc0,16,0);
    endtask
  endclass

  class axi_smoke_test extends uvm_test;
    `uvm_component_utils(axi_smoke_test)
    axi_agent agent;
    memory_scoreboard scoreboard;

    function new(string name, uvm_component parent);
      super.new(name,parent);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      agent = axi_agent::type_id::create("agent",this);
      scoreboard = memory_scoreboard::type_id::create("scoreboard",this);
    endfunction

    function void connect_phase(uvm_phase phase);
      agent.monitor.observed.connect(scoreboard.analysis_export);
    endfunction

    task run_phase(uvm_phase phase);
      smoke_sequence seq = smoke_sequence::type_id::create("seq");
      phase.raise_objection(this);
      seq.start(agent.sequencer);
      if (scoreboard.reads != 4 || scoreboard.writes != 4 ||
          scoreboard.checked_words != 22 || scoreboard.partial_writes != 1)
        `uvm_fatal("COUNTS","Missing observed transactions or data beats")
      `uvm_info("TOTALS",$sformatf("writes=%0d reads=%0d words=%0d",
                scoreboard.writes,scoreboard.reads,scoreboard.checked_words),UVM_LOW)
      phase.drop_objection(this);
    endtask
  endclass
  `include "regression.svh"
endpackage
