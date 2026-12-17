# ![AXI4 UVM Verification IP · 432 random transactions](docs/overview.svg)

[![CI status](https://github.com/Nitishkumar-eng/AXI4-UVM-Verification-IP/actions/workflows/uvm.yml/badge.svg?branch=main)](https://github.com/Nitishkumar-eng/AXI4-UVM-Verification-IP/actions/workflows/uvm.yml) [![MIT](https://img.shields.io/badge/license-MIT-087f70)](LICENSE)

**[Trace protocol requirements to tests and coverage](docs/verification-plan.md)**  
[Checker validation](#checker-validation) · [Run locally](#run-the-regression) · [Engineering portfolio](https://github.com/Nitishkumar-eng)

Reusable SystemVerilog UVM agents for driving and monitoring a 32-bit AXI4 bus. The regression checks a RAM, exercises out-of-order responses and connects the slave agent to a two-channel Pravaha DMA configuration.

[Verification plan](docs/verification-plan.md) · [Annotated waveforms](#outstanding-transactions) · [Verified regression](https://github.com/Nitishkumar-eng/AXI4-UVM-Verification-IP/actions/runs/48289663522)

[Supported profile](#supported-profile) · [Checker validation](#checker-validation) · [Releases](https://github.com/Nitishkumar-eng/AXI4-UVM-Verification-IP/releases)

| Verification | Details |
|---|---|
| [Run locally](#run-the-regression) | `bash run.sh` after setup |
| Regression | 432 constrained-random transactions, 18 targeted cross bins, seven protocol faults and 22 data corruptions. |
| Scope | The agent targets the AXI4 memory-mapped transaction types listed below. |

## Supported profile

The manager drives byte, halfword and word transfers in FIXED, INCR and WRAP bursts with 4-bit IDs. It can send two requests together using `axi_item.second`. The monitor pairs AW and W in issue order, matches B and R by ID and checks burst lengths, address legality and the 4 KiB rule. Assertions check payload stability on all five channels.

The active [slave agent](vip/axi_slave.svh) models sparse memory, applies byte strobes, inserts stalls and can return a younger request ahead of an older request with a different ID. It preserves order within an ID. The paired test uses disjoint locations so the completion-based scoreboard has an unambiguous reference.

| Burst | Beats | Start address |
|---|---|---|
| FIXED | 1–16 | Transfer-size aligned |
| INCR | 1–256 | Aligned or unaligned |
| WRAP | 2, 4, 8, 16 | Transfer-size aligned |

An unaligned INCR uses the remaining lanes of the first transfer, then advances on size-aligned boundaries. No burst may cross 4 KiB. The profile uses startup reset, up to two outstanding requests in the same direction and ordinary memory accesses. Exclusive transfers, user sidebands and mid-burst reset are outside the current scope.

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
python -m pip install verilator==5.48.0 z3-solver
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

The [burst sequence](example/regression.svh) randomizes [transaction fields](vip/axi_pkg.sv) with SystemVerilog constraints and Z3. Each seed (17, 101 and 2027) runs 32 randomized round trips plus directed cases, totaling 80 writes and 64 reads. The directed tests sweep zero through full byte masks, force different-ID and same-ID pairs, and end a 256-beat INCR exactly at a page boundary.

| Monitor observation | Regression requirement |
|---|---|
| Direction × burst × length | 18 legal bins per seed |
| WSTRB and IDs | All 16 masks and all 16 IDs in each direction |
| Outstanding traffic | Depths 1 and 2, both reads and writes |
| Backpressure | Both a stall and an acceptance on AW, W, B, AR and R |
| Responses | OKAY on both channels, SLVERR on B and DECERR on R in isolated tests |

See the [requirements-to-tests matrix](docs/verification-plan.md) for the bin definitions and pass criteria.

The DMA test connects an independent monitor and the slave agent to a pinned revision of [Pravaha](https://github.com/Nitishkumar-eng/AXI4-Based-Multi-Channel-DMA-Controller). Two channels copy 44 and 68 bytes. The first starts at 0xFF8 and crosses a page boundary. The scoreboard checks source reads and the test compares every destination word with its original pattern.

## Outstanding transactions

Each cell shows a rising-edge sample from seed 17. The green band spans the cycles with two requests outstanding after sampling. A response completes on a VALID/READY handshake. These examples use one beat per request.

### Read completion

AR accepts ID 3 and then ID 9 on consecutive cycles. The monitor uses RID to match the first returning word to the younger request at cycle 2. The older request completes at cycle 8.

![Read address handshakes at cycles 0 and 1 followed by completions in reverse ID order](docs/waveforms/reads.svg)

### Write completion

The two write addresses arrive at cycles 0 and 3. W transfers remain in issue order. The slave holds BVALID while BREADY is low, then the manager accepts BID 9 at cycle 7 and BID 3 at cycle 14.

![Write requests reach depth two before B responses complete in reverse order](docs/waveforms/writes.svg)

Run `python3 example/render_waveforms.py` after `bash run.sh` to render the current seed-17 log. To reproduce the published figures directly, use `python3 example/render_waveforms.py docs/waveforms/seed17.txt`. The renderer checks ID order, overlap and sample continuity.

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
