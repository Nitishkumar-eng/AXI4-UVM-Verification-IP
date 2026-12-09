package axi_pkg;
  import uvm_pkg::*;
  `include "uvm_macros.svh"

  class axi_item extends uvm_sequence_item;
    `uvm_object_utils(axi_item)
    bit is_write;
    rand bit [3:0] id;
    rand bit [1:0] burst = 1;
    rand bit [2:0] size = 2;
    rand bit [31:0] addr;
    rand int unsigned beats;
    rand bit [31:0] pattern;
    axi_item second;
    int unsigned received;
    bit reordered;
    logic [31:0] data[256];
    logic [3:0] strb[256];

    constraint legal_burst {
      size inside {[0:2]};
      burst inside {[0:2]};
      beats inside {[1:256]};
      if (burst == 0) beats <= 16;
      if (burst == 2) beats inside {2,4,8,16};
      if (burst != 1) (addr & ((32'd1 << size)-1)) == 0;
      if (burst == 1)
        ((addr & 32'hfff) >> size) + beats <= (4096 >> size);
    }

    function new(string name="axi_item");
      super.new(name);
    endfunction

    function bit supported();
      if (size > 2 || beats < 1 || beats > 256) return 0;
      if (burst != 1 && (addr & ((1 << size)-1)) != 0) return 0;
      case (burst)
        0: return beats <= 16;
        1: return (int'(addr[11:0]) >> size) + beats <= (4096 >> size);
        2: return beats inside {2,4,8,16};
        default: return 0;
      endcase
    endfunction

    function bit [31:0] address_at(int unsigned i);
      int unsigned mask, step_bytes;
      step_bytes = 1 << size;
      mask = step_bytes*beats - 1;
      if (i == 0 || burst == 0) return addr;
      if (burst == 2) return (addr & ~mask) | ((addr + step_bytes*i) & mask);
      return (addr & ~(step_bytes-1)) + step_bytes*i;
    endfunction

    function bit [3:0] lanes(int unsigned i);
      int unsigned first_lane, end_lane;
      first_lane = address_at(i) & 3;
      end_lane = ((first_lane >> size) + 1) << size;
      return 4'((1 << end_lane) - (1 << first_lane));
    endfunction
  endclass

  `include "axi_driver.svh"
  `include "axi_monitor.svh"
  `include "axi_slave.svh"

  class axi_agent extends uvm_agent;
    `uvm_component_utils(axi_agent)
    uvm_sequencer #(axi_item) sequencer;
    axi_driver driver;
    axi_monitor monitor;

    function new(string name, uvm_component parent);
      super.new(name,parent);
    endfunction

    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      monitor = axi_monitor::type_id::create("monitor",this);
      if (get_is_active() == UVM_ACTIVE) begin
        sequencer = new("sequencer",this);
        driver = axi_driver::type_id::create("driver",this);
      end
    endfunction

    function void connect_phase(uvm_phase phase);
      if (get_is_active() == UVM_ACTIVE)
        driver.seq_item_port.connect(sequencer.seq_item_export);
    endfunction
  endclass
endpackage
