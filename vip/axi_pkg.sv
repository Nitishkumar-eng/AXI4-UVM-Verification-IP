package axi_pkg;
  import uvm_pkg::*;
  `include "uvm_macros.svh"

  class axi_item extends uvm_sequence_item;
    `uvm_object_utils(axi_item)
    bit is_write;
    bit [31:0] addr;
    int unsigned beats;
    logic [31:0] data[16];
    logic [3:0] strb[16];

    function new(string name="axi_item");
      super.new(name);
    endfunction

    function bit supported();
      return addr[1:0] == 0 && beats inside {[1:16]} &&
             int'(addr[11:0]) + 4*beats <= 4096;
    endfunction
  endclass

  `include "axi_driver.svh"
  `include "axi_monitor.svh"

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
