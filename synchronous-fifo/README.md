# Synchronous FIFO

An 8-entry × 8-bit synchronous FIFO in Verilog, where the write and read interfaces share a single clock. Verified with a self-checking testbench containing a reference-model scoreboard.

**Result: 15 directed tests · 287 checks · 0 errors · ALL TESTS PASSED** (Vivado XSim, 100 MHz)

## Design specifications

| Parameter | Value |
|---|---|
| Depth | 8 entries |
| Data width | 8 bits (64 bits total storage) |
| Clock | Single clock, 10 ns period (100 MHz) in the testbench |
| Reset | Active-high, asynchronous; clears pointers, count, and `data_out` |
| Pointers | 3-bit write/read pointers, wrap automatically from 7 to 0 |
| Occupancy counter | 4 bits, range 0–8 |
| Read output | Registered; updates only on an accepted read, holds its value otherwise |
| Flags | `full = (count == 8)`, `empty = (count == 0)` |

## Architecture

The memory is an array of eight 8-bit words. On each rising clock edge, a write is accepted when `wr_en` is high and the FIFO is not full; a read is accepted when `rd_en` is high and the FIFO is not empty.

Instead of comparing pointers, the design keeps a 4-bit **occupancy counter**: it increments on a write-only cycle, decrements on a read-only cycle, and holds when both or neither operation is accepted. The flags are decoded directly from the counter, so they update on the same edge as the operation that caused them — there is no synchronizer latency, unlike an asynchronous FIFO.

Acceptance depends on the status **before** the clock edge, which makes simultaneous operations at the boundaries well defined:

| Condition before edge | `wr_en` | `rd_en` | Accepted operation | Count |
|---|---|---|---|---|
| Not full, not empty | 1 | 1 | Read and write | unchanged |
| Full | 1 | 1 | Read only (write rejected) | −1 |
| Empty | 1 | 1 | Write only (read rejected) | +1 |
| Full | 1 | 0 | Rejected (overflow protected) | unchanged |
| Empty | 0 | 1 | Rejected (underflow protected) | unchanged |

Rejected writes/reads never alter the stored data.

## Verification

`tb/tb_sync_fifo.v` drives stimulus on falling clock edges and checks the DUT against a reference model (model memory, pointers, and count). Every transaction checks `data_out`, `full`, and `empty` against the model.

| # | Test | Expected behaviour |
|---|---|---|
| 1 | Reset | `full=0`, `empty=1`, `data_out=00` |
| 2–3 | Single write / read | `A1` written, then read back |
| 4 | Underflow | Read at empty rejected, `data_out` holds |
| 5–6 | Fill / overflow | `full` after 8 writes; 9th write rejected |
| 7 | Simultaneous at full | Read accepted, write rejected |
| 8 | Simultaneous, normal | Both accepted, count unchanged |
| 9 | Drain | Data returned in write order, `empty` asserts |
| 10 | Simultaneous at empty | Write accepted, read rejected |
| 11 | Simultaneous, one item | Read and write both accepted |
| 12 | Pointer wraparound | 3 rounds of fill/drain, pointers wrap correctly |
| 13 | Continuous traffic | Sustained simultaneous read/write, count stable |
| 14–15 | Reset during activity | Contents cleared, normal operation resumes |

Full console output: [results/simulation-log.txt](results/simulation-log.txt)

## Waveforms

Full simulation (0 to ~1.9 µs):

![Full waveform](results/waveform-full.png)

Zoomed view — reset, single write/read, fill, overflow, simultaneous operations:

![Zoomed waveform](results/waveform-zoomed.png)

## How to run

1. Create a Vivado project and add `rtl/sync_fifo.v` as a design source.
2. Add `tb/tb_sync_fifo.v` as a simulation source, with `tb_sync_fifo` as the simulation top.
3. Run Behavioral Simulation, then `run all` in the Tcl console.
4. The console prints the transaction log and ends with the verification report (287 checks, 0 errors).

## Design considerations

- `data_out` is registered, so read data appears after the edge that samples `rd_en`; downstream logic should use its own read-valid signal.
- Boundary behaviour is conservative: no pass-through at full or empty, so the producer must respect `full`.
- The asynchronous reset should have its release synchronized to `clk` in a larger system.
- Future work: parameterized depth/width, randomized stimulus, and SystemVerilog assertions.
