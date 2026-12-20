# Asynchronous FIFO

An 8-entry × 8-bit asynchronous FIFO in Verilog for transferring data between two independent clock domains, using Gray-coded pointers and two-flop synchronizers for safe clock-domain crossing (CDC). Verified with a self-checking testbench with monitors and a scoreboard.

**Result: 9 tests · 526 checks · 0 errors · ALL TESTS PASSED** (Vivado XSim)

## Design specifications

| Parameter | Value |
|---|---|
| Depth / width | 8 entries × 8 bits (64 bits total) |
| Write clock | `wr_clk`, 100 MHz (10 ns period) |
| Read clock | `rd_clk`, ~71.43 MHz (14 ns period) |
| Reset | Active-high, asynchronous, shared by both domains |
| Pointers | 4 bits each (3 address bits + 1 wrap bit), binary and Gray-coded |
| CDC technique | Gray-coded pointers through two-flop synchronizers |
| Flags | Registered `full` (write domain) and `empty` (read domain) |
| Read output | Registered; updates only on an accepted read |

## Architecture

Each domain keeps a binary pointer for memory addressing and a Gray-coded pointer for crossing to the other domain. A Gray code changes only one bit between adjacent values, so a pointer sampled mid-change in the other domain is at worst one count out of date. The extra wrap bit distinguishes a full FIFO from an empty one after wraparound.

- **Full** is set when the next write Gray pointer equals the synchronized read Gray pointer with its two MSBs inverted.
- **Empty** is set when the next read Gray pointer equals the synchronized write Gray pointer.
- Because pointer information takes a few destination-clock cycles to cross, the flags **lag the true state** — `full` may stay high briefly after a read, `empty` briefly after a write. This makes both flags conservative: they can delay a transfer, but never allow overflow or underflow. Measured flag-release latency was roughly 20–40 ns (about three destination-clock edges).

| Signal path | From | To | Used for |
|---|---|---|---|
| `wr_gray → wr_gray_r1 → wr_gray_r2` | `wr_clk` | `rd_clk` | `empty` flag |
| `rd_gray → rd_gray_w1 → rd_gray_w2` | `rd_clk` | `wr_clk` | `full` flag |

## Verification

`tb/tb_async_fifo.v` generates the two independent clocks and drives stimulus on falling edges. Since the flags lag through the synchronizers, the scoreboard checks behaviour rather than cycle-by-cycle flag values:

1. **Data order** — every accepted read returns the next value written
2. **No overflow** — no write accepted while the FIFO truly holds 8 items
3. **No underflow** — no read accepted while truly empty
4. **Flag consistency** — after settling, `full`/`empty` match true occupancy
5. **Reset** — `full=0`, `empty=1`, `data_out=00`

| # | Test | Result |
|---|---|---|
| 1 | Reset | Passed |
| 2 | Single write and read | `01` returned after synchronizer delay |
| 3 | Underflow | 5 reads at empty rejected, `data_out` holds |
| 4 | Fill and overflow | 8 accepted, 4 rejected, `full=1` |
| 5 | Drain and underflow | 8 read in order, 4 rejected, `empty=1` |
| 6 | Full release latency | `full` falls after synchronizer delay |
| 7 | Streaming, fast writer | 87 of 120 writes accepted, no overflow, data in order |
| 8 | Streaming, slow writer | 60 writes read back in order, no underflow |
| 9 | Reset during activity | Old data cleared, new data returned correctly |

**Totals:** 168 writes accepted / 37 rejected · 165 reads accepted / 334 rejected · **526 checks, 0 errors**

Full console output: [results/simulation-log.txt](results/simulation-log.txt)

## Waveforms

Full simulation (0 to ~9.4 µs) — note the visibly different write/read clock periods:

![Full waveform](results/waveform-full.png)

Zoomed view — reset, single transfer, fill/overflow, drain, flag latency:

![Zoomed waveform](results/waveform-zoomed.png)

## How to run

1. Create a Vivado project and add `rtl/async_fifo.v` as a design source.
2. Add `tb/tb_async_fifo.v` as a simulation source, with `tb_async_fifo` as the simulation top.
3. Run Behavioral Simulation, then `run all` in the Tcl console.
4. The console prints timestamped transfers and ends with the verification report (526 checks, 0 errors).

## Design considerations

- RTL simulation cannot show metastability; a real design needs CDC constraints and static CDC checks on the Gray-pointer paths.
- Synchronizers are applied to the Gray pointers, not the data bits — data crosses through the memory array.
- Conservative flags cost some throughput (33 of 120 fast-writer requests were rejected while `full` was high).
- Reset release should be synchronized into each clock domain in a larger system.
- Future work: parameterized depth/width, randomized clock phases, and almost-full/almost-empty flags.
