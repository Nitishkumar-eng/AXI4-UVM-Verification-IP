package axi_pkg;
  import uvm_pkg::*;
  `include "uvm_macros.svh"

  class axi_item extends uvm_sequence_item;
    `uvm_object_utils(axi_item)
    bit is_write;
    bit [3:0] id;
    bit [1:0] burst = 1;
    // An optional second request exercises two outstanding transactions.
    axi_item second;
    int unsigned received;
    bit reordered;
    bit [31:0] addr;
    int unsigned beats;
    logic [31:0] data[16];
    logic [3:0] strb[16];

    function new(string name="axi_item");
      super.new(name);
    endfunction

    function bit supported();
      if (addr[1:0] != 0 || beats < 1 || beats > 16) return 0;
      case (burst)
        0: return 1;
        1: return int'(addr[11:0]) + 4*beats <= 4096;
        2: return beats inside {2,4,8,16};
        default: return 0;
      endcase
    endfunction

    function bit [31:0] address_at(int unsigned i);
      int unsigned mask;
      mask = 4*beats - 1;
      case (burst)
        0: return addr;
        2: return (addr & ~mask) | ((addr + 4*i) & mask);
        default: return addr + 4*i;
      endcase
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
