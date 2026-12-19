# 32-bit pipelined RISC-V SoC with AXI4-Lite and APB4

An educational SystemVerilog SoC for an RTL design and verification portfolio. The five-stage pipeline implements an RV32I subset, separate instruction and data memories, and an APB4 GPIO peripheral accessed through AXI4-Lite. The enclosing delivery includes the original uploaded ZIP. The revision builds independently.

## Results

Verilator with assertions and four-state Icarus Verilog each passed all 29 CPU programs. The reference model scoreboards checked 4,126 instruction retirements and 667 completed stores per simulator. Both simulators passed the bridge test at zero and three APB wait cycles, the cold/warm reset and minimum-depth memory test, and the demo that halts with LED value `0x08`.

The directed workload retired 95 instructions in 204 cycles with pipelined issue and 556 cycles with non-overlapped issue. This is a 2.73× cycle-count ratio for that workload, using the same datapath and memory latency.

On the fixed-ROM demo top, Yosys Xilinx 7-series mapping reduced logic LUT primitives from 1,597 to 1,261 and FDREs from 1,282 to 787. The revised register file mapped to 12 RAM32M distributed RAM primitives. An independent nextpnr ECP5 route improved Fmax from 49.39 to 56.11 MHz using the same 100 MHz target and seed. Both runs missed 100 MHz. [Engineering results](docs/verification_results.md)

## Run on Windows with Vivado

Extract the project on a Windows host with Vivado and 7-series device support. The batch file uses `VIVADO_BIN` first, then searches PATH and common AMD/Xilinx install roots. Set the actual directory if it is installed somewhere else.

```bat
set "VIVADO_BIN=C:\path\to\Vivado\bin"
run_vivado.bat xc7a35tcpg236-1 1
```

The first argument is the FPGA part, with an Artix-7 example as the default. The second argument selects synthesis and route (`1`, default) or synthesis only (`0`). Each run gets its own `build_vivado\run_*\` directory. Check the XSim PASS lines and WDB files under `sim`. The part subdirectory receives utilization, timing, constraint and DRC reports and checkpoints. Inspect setup, hold, route status and unconstrained paths before claiming closure.

The Windows runner was updated and statically checked in Linux. Executing it and collecting Artix-7 timing and DRC require access to an installed Vivado/XSim. The design flow uses a 10 ns internal clock and out-of-context synthesis. Confirm the board, part, oscillator, reset polarity and pin constraints before planning hardware work.

## Reproduce the Linux evidence

```sh
bash scripts/run_verilator.sh
bash scripts/run_iverilog.sh
bash scripts/run_open_fpga.sh
```

The scripts need Python 3 and the relevant tools on PATH. Verilator also needs a C++20 toolchain. The open FPGA flow uses Yosys and nextpnr-ecp5. Tool executable overrides are `VERILATOR`, `IVERILOG`, `VVP`, `YOSYS` and `NEXTPNR_ECP5`. The FPGA flow defaults to `build/open_fpga` and accepts an artifact directory as its first argument. Use `tools/make_tests.py` to regenerate the checked-in test vectors and expectations.

| Path | Contents |
|---|---|
| `rtl/` | CPU, SoC, bridge, peripheral and demo top |
| `tb/` | CPU reference-model scoreboard, bridge, reset and demo testbenches |
| `programs/` | Deterministic directed, random and fault vectors, reference traces and expected outcomes |
| `reports/` | Fresh simulation and EDA logs, VCDs, timing JSON, SDF and utilization data |
| `docs/` | Engineering results, architecture and interview discussion |

## Design scope

The CPU supports RV32I integer ALU, immediate, branch, jump and load/store operations and a blocking FENCE. EBREAK ends the demo. ECALL and other faulting instructions report a diagnostic halt and fault PC. Register reads return zero after reset and x0 stays hardwired to zero. Data RAM contents are unspecified after reset.

The shared-clock bridge accepts AW/W in either order, arbitrates complete writes and pending reads, drives APB4 byte strobes, and holds AXI responses under backpressure. The design omits privileged traps, CSRs, interrupts, caches, external bus masters and board I/O timing constraints. Its verification covers the implemented subset and tested scenarios. [RISC-V RV32I specification](https://docs.riscv.org/reference/isa/unpriv/rv32.html) · [AMD Vivado timing summary reference](https://docs.amd.com/r/en-US/ug835-vivado-tcl-commands/report_timing_summary)
