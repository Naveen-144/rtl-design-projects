# RTL Design Projects

Verilog RTL design and functional verification projects by **Naveen Kumar R**, focused on digital design, FIFO architectures, clock-domain crossing, and self-checking testbenches.

## Projects

| Project | Description | Verification result | Status |
|---|---|---|---|
| [Synchronous FIFO](synchronous-fifo/) | 8-entry × 8-bit FIFO in a single clock domain, with wrapping pointers and an occupancy counter | 15 tests · **287 checks · 0 errors** | ✅ Completed |
| [Asynchronous FIFO](asynchronous-fifo/) | 8-entry × 8-bit FIFO across independent write/read clocks, using Gray-coded pointers and two-flop synchronizers | 9 tests · **526 checks · 0 errors** | ✅ Completed |
| 1×3 Router | Packet router with header/payload/parity handling, FSM control, and three output FIFOs | — | 🚧 In progress |

## Skills demonstrated

- **RTL design:** Verilog HDL, FSMs, counters, pointer-based memory addressing
- **Clock-domain crossing:** Gray-code pointer transfer, two-flop synchronizers, conservative full/empty flags
- **Functional verification:** self-checking testbenches, reference-model scoreboards, directed boundary-case testing (overflow, underflow, simultaneous read/write, wraparound, reset during activity)
- **Tools:** Xilinx Vivado, XSim behavioral simulation

## Repository structure

Each project follows the same layout:

```text
project-name/
├── README.md        # design, testbench, results, how to run
├── rtl/             # synthesizable Verilog source
├── tb/              # self-checking testbench + waveform configuration
└── results/         # simulation log and waveform screenshots
```
