# AXI4 UVM Verification IP

[![AXI4 VIP regression](https://github.com/Nitishkumar-eng/AXI4-UVM-Verification-IP/actions/workflows/uvm.yml/badge.svg)](https://github.com/Nitishkumar-eng/AXI4-UVM-Verification-IP/actions/workflows/uvm.yml)

A SystemVerilog UVM manager agent for testing memory-mapped AXI4 targets. The example checks a 4 KiB RAM, then repeats the test with deliberately corrupted read data to verify the scoreboard.

## First milestone

The active agent issues one transaction at a time using aligned 32-bit INCR bursts of 1–16 beats, fixed implicit ID zero and OKAY responses. It drives AW and W independently and stalls B and R. The interface checks payload stability under backpressure on all five channels. Apply reset at startup. Mid-transaction reset, multiple IDs, narrow transfers, FIXED and WRAP bursts are future work.

```mermaid
flowchart TD
  S[Smoke sequence] --> Q[Sequencer]
  Q --> D[Manager driver]
  D --> I[AXI4 interface]
  I <--> T[Example RAM]
  I --> M[Monitor]
  M -->|Completed bursts| B[Byte scoreboard]
```

## Run the regression

Use Linux with Python 3.12, a C++ compiler, GNU Make and Git. Run these commands from the repository root in a Python virtual environment.

```bash
python -m pip install verilator==5.48.0
git clone https://github.com/accellera-official/uvm-core.git
git -C uvm-core checkout 78c06547a2a0a29b3dc9dcafae62b75b2ff61544
bash run.sh
```

| Test | Expected observation |
|---|---|
| Single word at 0x40 | Read back 0x1234ABCD |
| Masked overwrite at 0x40 | Strobe 0101 updates lanes 0 and 2, yielding 0x12CBAB32 |
| Four beats at 0x100 | Each word retains a different pattern |
| Sixteen beats at 0xFC0 | Last word starts at 0xFFC, ending exactly at the page boundary |
| Fault injection | Flipping one bit per read word produces exactly 22 mismatches |

The normal run requires four writes, four reads, 22 checked words and zero errors. The negative run must reach the same totals and detect every injected fault. Inspect `build/smoke.log` and `build/corrupt.log`, also available as CI artifacts.

## Reuse the agent

Compile [axi_if.sv](vip/axi_if.sv) before [axi_pkg.sv](vip/axi_pkg.sv) and add `vip/` to the include path. Connect the interface to your target and register it as `vif` for the agent's children as shown in [top.sv](example/top.sv). Start sequences on `agent.sequencer`. Set the agent's `is_active` configuration to `UVM_PASSIVE` for observation only.

The monitor reconstructs transactions from accepted bus transfers and publishes them on `agent.monitor.observed`. The [example scoreboard](example/test_pkg.sv) tracks written bytes and flags reads from uninitialized addresses. Replace it with a model of your target when checking peripherals.
