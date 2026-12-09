# AXI4 verification plan

Run `bash run.sh` from the repository root. The [CI workflow](../.github/workflows/uvm.yml) uploads the logs as `simulation-logs`. Each requirement below points to a stimulus and an observable pass condition. A missing log, failed check or timeout fails the regression.

## Requirements and tests

| ID | Requirement | Stimulus | Evidence and pass condition |
|---|---|---|---|
| GEN-01 | Generate legal constrained traffic | [burst_sequence](../example/regression.svh) calls [axi_item.randomize](../vip/axi_pkg.sv) 32 times per seed | Each solve succeeds and each readback passes. The independent monitor rejects an unsupported shape. |
| BUR-01 | Exercise FIXED, INCR and WRAP in both directions | Directed lengths 1, 4, 16 where legal, plus a 256-beat INCR | Each burst log reports `cross=18/18` and `max256=1`. The 256-word transfer ends at 0xFFF. |
| BUR-02 | Route bytes for narrow and initially unaligned transfers | Seven bytes at 0x701, eight wrapping halfwords at 0x71E and five word-sized INCR beats from 0x803 | [Byte scoreboard](../example/test_pkg.sv) checks active lanes independently. The first unaligned beat uses lane 3, followed by four full words. `sizes=111 unaligned=1` |
| STR-01 | Preserve every disabled byte | Initialize 16 words, invert the data, then sweep WSTRB from 0 through 15 | Each readback matches the byte model. `strobes=ffff` includes zero and full masks. |
| ORD-01 | Track IDs and outstanding depths | Sweep IDs 0–15 and issue pairs with IDs 3/9 and 3/3 | Both ID masks are `ffff`. Each direction reaches depths 1 and 2. Depth counts accepted addresses until accepted B or final R. |
| ORD-02 | Match responses by ID and retain FIFO order per ID | [Slave](../vip/axi_slave.svh) selects the younger eligible ID first | Each seed shows reordered reads and writes. The [monitor](../vip/axi_monitor.svh) matches the oldest request for each ID. Read data must match the corresponding address. |
| BP-01 | Stall and accept transfers on every channel | Deterministic target stalls and manager response delays | `accepted=11111 blocked=11111` in AW, W, B, AR, R order. [Assertions](../vip/axi_if.sv) require stable VALID and payload through the stall. |
| RESP-01 | Observe each supported response | Normal bursts, `write_slverr`, `read_decerr` | B and R masks index response encoding from bit 0. Clean runs use 0001/0001, write error 0100/0001, read error 0001/1000. [Fault runner](../example/check_faults.py) verifies 4 BRESP and 22 RRESP errors. |
| CHK-01 | Reject malformed responses | Wrong BID/RID, early or missing RLAST and changing stalled RDATA | The first fatal report names BID, RID or RLAST as appropriate. The stability fault must trigger AXI_R_HOLD. |
| DAT-01 | Detect corrupted read data | [RAM](../example/ram.sv) with and without `+corrupt` | Smoke checks 22 words with zero errors. The corrupted run must identify exactly 22 byte mismatches. |
| DMA-01 | Interoperate with the pinned Pravaha DMA | [dma_test](../example/regression.svh) launches simultaneous 44- and 68-byte copies | Both channels finish once. Six read/write burst pairs move 28 words. All destinations match. |

## Interpreting results

The three burst logs correspond to seeds 17, 101 and 2027. Each must reach all bins independently. The burst cross groups lengths into 1, 2–15, 16 and 17–256. FIXED has three groups, INCR four and WRAP two. Multiplying nine legal combinations by two directions gives 18. Only INCR permits the long group. The randomized portion caps bursts at 32 beats. Directed traffic covers the maximum and sweeps IDs and strobes.

Response masks accumulate on accepted handshakes. The negative tests exercise SLVERR on B and DECERR on R. EXOKAY, exclusive accesses, mid-transfer reset, and depths above two are outside this plan. The coverage counters describe observed functional events and do not measure RTL line or toggle coverage.
