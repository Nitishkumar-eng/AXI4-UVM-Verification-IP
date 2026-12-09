# AXI4 UVM Verification IP

[![AXI4 VIP regression](https://github.com/Nitishkumar-eng/AXI4-UVM-Verification-IP/actions/workflows/uvm.yml/badge.svg)](https://github.com/Nitishkumar-eng/AXI4-UVM-Verification-IP/actions/workflows/uvm.yml)

A SystemVerilog UVM manager agent for testing memory-mapped AXI4 targets. The example checks a 4 KiB RAM, then repeats the test with deliberately corrupted read data to verify the scoreboard.

## Supported profile

The manager drives 32-bit aligned, full-width FIXED, INCR and WRAP bursts with 4-bit IDs. It can send two requests together using `axi_item.second`. The monitor pairs AW and W in issue order, matches B and R by ID and checks burst lengths, address legality and the 4 KiB rule. Assertions check payload stability on all five channels.

The active [slave agent](vip/axi_slave.svh) models sparse memory, applies byte strobes, inserts stalls and can return a younger request ahead of an older request with a different ID. It preserves order within an ID. The paired test uses disjoint locations so the completion-based scoreboard has an unambiguous reference.

The supported range is 1–16 beats, with WRAP lengths limited to 2, 4, 8 and 16. Apply reset at startup. Narrow and unaligned transfers, exclusive accesses, user sidebands, mid-burst reset and programmable error responses in the reusable slave are outside this profile.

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
git clone https://github.com/Nitishkumar-eng/AXI4-Based-Multi-Channel-DMA-Controller.git pravaha
git -C pravaha checkout c6efa974d3121f37a36ffef4c46b13a42e9c3adb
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

## Burst and integration tests

The [extended regression](example/regression.svh) runs three seeds (17, 101 and 2027). Each seed issues eight directed round trips, 32 randomized legal round trips and two pairs of writes and reads, for 44 writes and 44 reads. Explicit functional coverage counters cross direction, burst kind and length group (1, 2–15, 16). Single-beat WRAP is excluded in each direction, leaving 16 legal bins. Each seed must hit every bin and demonstrate both B and R reordering. These are functional bins for this test plan.

The DMA test connects an independent monitor and the slave agent to a pinned revision of [Pravaha](https://github.com/Nitishkumar-eng/AXI4-Based-Multi-Channel-DMA-Controller). Two channels copy 44 and 68 bytes. The first starts at 0xFF8 and crosses a page boundary. The scoreboard checks source reads and the test compares every destination word with its original pattern.

## Checker validation

The [fault runner](example/check_faults.py) runs seven isolated simulations after the clean tests. Only the example RAM injects faults. Each invocation must produce the intended diagnostic. A timeout fails the regression.

| RAM stimulus | Required result |
|---|---|
| Unexpected write or read ID | First fatal report is BID or RID respectively |
| RLAST asserted early or suppressed | First fatal report is RLAST in each case |
| SLVERR for each write response | Four BRESP errors, all transactions completed |
| DECERR for each read beat | 22 RRESP errors, all transactions completed |
| RDATA changes during a stall | AXI_R_HOLD assertion terminates simulation |

SLVERR and DECERR are valid AXI responses. They violate the example test's expectation that every access succeeds. After building, run `python3 example/check_faults.py` to repeat the seven cases, or `build/obj/Vtop +fault=early_last` to inspect one failure. GitHub Actions retains each log in the simulation-logs artifact.

## Reuse the agent

Compile [axi_if.sv](vip/axi_if.sv) before [axi_pkg.sv](vip/axi_pkg.sv) and add `vip/` to the include path. Connect the interface to your target and register it as `vif` for the agent's children as shown in [top.sv](example/top.sv). Start sequences on `agent.sequencer`. Set the agent's `is_active` configuration to `UVM_PASSIVE` for observation only.

The monitor reconstructs transactions from accepted bus transfers and publishes them on `agent.monitor.observed`. The [example scoreboard](example/test_pkg.sv) tracks written bytes and flags reads from uninitialized addresses. Replace it with a model of your target when checking peripherals.
