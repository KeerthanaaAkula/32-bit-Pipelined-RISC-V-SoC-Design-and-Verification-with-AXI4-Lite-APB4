# 32-bit Pipelined RISC-V SoC — RTL Design, AMBA Integration & FPGA Verification

**Five-stage SystemVerilog processor implementing an RV32I subset, with hazard resolution, memory-mapped peripherals, AXI4-Lite/APB4 integration, ISA-reference verification, and 100 MHz internal Artix-7 post-route timing.**

This project implements a compact processor-based SoC from instruction execution through peripheral transactions and FPGA implementation. It demonstrates how CPU microarchitecture, bus protocols, synthesizable RTL, hardware verification, and timing/resource optimization work together in a reproducible engineering flow.

[Microarchitecture & design notes](docs/engineering_notes.md) · [Verification results](docs/verification_results.md) · [Latest Vivado reports](build_vivado/run_17320_23458/synth_xc7a35tcpg236-1/) · [Simulation evidence](reports/)

## Engineering highlights

| **5 stages** | **100 MHz** | **29 / 29** | **2.73×** |
| :---: | :---: | :---: | :---: |
| In-order CPU pipeline | Internal Artix-7 timing met | CPU programs passed per simulator | Cycle-count ratio on directed workload |

| Design area | Implementation |
| --- | --- |
| **CPU microarchitecture** | 32-bit in-order IF/ID/EX/MEM/WB pipeline, stage-valid bits, instruction decode, immediate generation, ALU and register file |
| **Pipeline control** | EX/MEM and MEM/WB forwarding, load-use interlocks, pipeline stalls, branch redirects, wrong-path invalidation and single retirement during memory waits |
| **RISC-V ISA** | RV32I-subset integer ALU, shifts, signed/unsigned comparisons, branches, jumps, byte/halfword/word load/store operations and blocking FENCE |
| **AMBA SoC integration** | AXI4-Lite master and APB4 bridge; independent AW/W handshakes, registered READY, read/write arbitration, wait states, byte enables and response backpressure |
| **Memory subsystem** | Separate instruction ROM and data RAM, memory-mapped GPIO/scratch registers, alignment checks, distributed-RAM register-file inference |
| **Functional verification** | Python ISA reference model, SystemVerilog retirement/store scoreboards, SVA, directed and seeded-random instruction programs, fault and reset testing |
| **FPGA implementation** | Artix-7 Vivado synthesis and place-and-route, static timing analysis, resource utilization, Yosys technology mapping and nextpnr ECP5 timing comparisons |

## Processor and SoC architecture

```text
 Instruction ROM
       │
       ▼
      IF ──► ID ──► EX / ALU ──► MEM ──► WB
              ▲          ▲          │       │
              │          └──────────┴───────┘
              │           Operand forwarding
              │                             │
              └── Register file ◄───────────┘

 MEM ──► Local data RAM
     └─► AXI4-Lite master ──► AXI4-Lite/APB4 bridge
                              └─► GPIO / scratch / ID registers
```

- **Pipeline hazards:** EX/MEM and MEM/WB bypassing avoid unnecessary register-file round trips. A load-use interlock holds the PC and IF/ID state and inserts a bubble; blocking memory latency freezes preceding stages until completion.
- **Control flow and faults:** Branch redirects invalidate younger pipeline stages. Illegal encodings, alignment violations and unmapped or failing accesses produce a diagnostic halt and fault PC without committing the faulting instruction's architectural side effects.
- **Register-file optimization:** Validity-bit reset preserves architectural zero-on-reset behavior without resetting the data array, enabling distributed RAM inference while retaining same-cycle write-back bypass and hardwired x0.
- **Bus integration:** AW and W can be accepted independently in either order. The shared-clock bridge executes APB setup/access phases, supports PREADY wait cycles and PSLVERR-to-SLVERR translation, and holds AXI B/R responses under backpressure.

### Default address map

| Resource | Address / organization |
| --- | --- |
| Instruction ROM | 1,024 words from instruction address 0x00000000 |
| Local data RAM | 256 words, 0x00000000–0x000003FF (separate data address space) |
| GPIO | 0x40000000 |
| Scratch register | 0x40000004 |
| Read-only ID | 0x40000008 |

[Architecture diagram, memory map and interface details](docs/engineering_notes.md)

## FPGA implementation results

**Latest implementation:** AMD/Xilinx Artix-7 `xc7a35tcpg236-1` · Vivado 2025.2 · out-of-context post-route analysis · 10 ns internal clock period.

| Metric | Recorded result |
| --- | ---: |
| Internal clock target | **100 MHz — met** |
| Worst setup slack (WNS) | **+0.617 ns** |
| Worst hold slack (WHS) | **+0.098 ns** |
| Total negative setup / hold slack | 0.000 ns / 0.000 ns |
| Failing setup / hold endpoints | 0 / 0 |
| Routing | 1,670 / 1,670 routable nets; 0 routing errors |
| Slice LUTs | 1,140 / 20,800 (5.48%) |
| Slice registers | 722 / 41,600 (1.74%) |

[Post-route timing](build_vivado/run_17320_23458/synth_xc7a35tcpg236-1/post_route_timing.rpt) · [Utilization](build_vivado/run_17320_23458/synth_xc7a35tcpg236-1/post_route_utilization.rpt) · [Route status](build_vivado/run_17320_23458/synth_xc7a35tcpg236-1/post_route_status.rpt)

### Architecture and resource optimization

Independent Yosys Xilinx 7-series technology mapping compared the original and revised fixed-ROM demo top using the same mapping flow.

| Mapped primitive | Original | Revised | Improvement |
| --- | ---: | ---: | ---: |
| Logic LUT2–LUT6 | 1,597 | 1,261 | 21.0% fewer |
| FDRE flip-flops | 1,282 | 787 | 38.6% fewer |
| RAM32M distributed RAM | 0 | 12 | Register-file RAM inference |
| CARRY4 | 74 | 62 | Fewer carry primitives |

An independent nextpnr ECP5 comparison on LFE5U-25F-6 (same seed and 100 MHz optimization target) improved routed Fmax from **49.39 MHz to 56.11 MHz** (+13.6%). A separate revised-design run met the 50 MHz ECP5 setup constraint with +2.177 ns slack; the 100 MHz closure above is specific to the Artix-7 Vivado run.

These results are device- and tool-specific implementation measurements, not physical silicon or board-level benchmarks. The internal Artix-7 timing result is out of context and excludes external board I/O timing.

[Detailed optimization and ECP5 results](docs/verification_results.md)

## Pipeline performance

A directed workload of **95 retired instructions** compares pipelined execution against non-overlapped issue using the same datapath and memory latency.

| Execution mode | Cycles | Cycles per instruction |
| --- | ---: | ---: |
| Non-overlapped issue | 556 | 5.85 |
| Five-stage pipeline | 204 | 2.15 |

**2.73× cycle-count ratio** for this workload, reflecting the benefit of overlapped issue, forwarding and interlocks. This is a workload-specific simulated comparison, not a general performance or measured clock-frequency claim.

[Directed Vivado XSim log](build_vivado/run_17320_23458/sim/directed.log) · [Reference comparison](docs/verification_results.md)

## Functional verification and debugging

The Python sequential ISA model generates independent architectural expectations; SystemVerilog scoreboards check the retirement PC, instruction, destination register/value and completed store address, data and byte strobes. Terminal GPIO, fault PC/code and completion counts verify end-to-end behavior.

| Verification metric | Recorded result |
| --- | ---: |
| CPU programs (Verilator and Icarus Verilog) | 29/29 passed per simulator |
| Instruction retirements checked | 4,126 per simulator |
| Completed stores checked | 667 per simulator |
| Operation and branch-outcome bins in passing traces | 50 |
| AXI/APB transfers | 22 per wait setting per simulator (0 and 3 APB wait cycles) |
| Cold/warm reset and minimum-depth memory | Passed |
| XSim directed CPU test | PASS; 95 retirements, 204 cycles |
| XSim bridge test (3 wait cycles) | PASS; 22 transfers |
| XSim demo | PASS; LED 0x08, fault 0 |

Test cases cover operand dependencies, signed/unsigned memory accesses, taken and untaken branches, JAL/JALR, illegal instructions, alignment and MMIO faults, partial AXI writes, APB byte strobes, wait states, backpressure and reset. Assertions check memory request stability, x0 behavior, APB phase/wait stability and AXI response stability.

[Verification methodology](docs/verification_results.md) · [Raw regression artifacts](reports/) · [XSim logs and waveforms](build_vivado/run_17320_23458/sim/) · [Demo log](build_vivado/run_17320_23458/sim/portfolio_demo_sim.log)

![AXI4-Lite/APB4 bridge waveform rendered from a Verilator VCD](reports/bridge_waveform.png)

## Reproduce the engineering flow

### Linux — RTL regression and open FPGA tools

Install Python 3, Verilator with a C++20 toolchain, Icarus Verilog, Yosys and nextpnr-ecp5. From the repository root:

```bash
bash scripts/run_verilator.sh
bash scripts/run_iverilog.sh
bash scripts/run_open_fpga.sh
ECP5_FREQ_MHZ=50 bash scripts/run_open_fpga.sh build/open_fpga_50
```

Use `tools/make_tests.py` to regenerate the deterministic vectors and reference expectations. Tool paths can be overridden with `VERILATOR`, `IVERILOG`, `VVP`, `YOSYS` and `NEXTPNR_ECP5`.

### Windows — Vivado simulation and implementation

Use Vivado with 7-series device support. Set `VIVADO_BIN` to the actual installation directory if it is not on PATH.

```bat
set "VIVADO_BIN=C:\path\to\Vivado\bin"
run_vivado.bat xc7a35tcpg236-1 1
```

Use `0` as the second argument for synthesis only. Each run produces a separate `build_vivado/run_*` directory containing simulation logs, waveforms, reports and checkpoints. A [PYNQ-Z2 standalone PL target](PYNQ_Z2.md) is also provided as board-specific integration source; physical-board validation is separate from the Artix-7 implementation and simulated GPIO demonstration.

## Repository map

| Path | Contents |
| --- | --- |
| [`rtl/`](rtl/) | CPU pipeline, SoC, AXI4-Lite master/bridge, peripherals and demo top |
| [`tb/`](tb/) | CPU reference scoreboards, bus, reset and demo testbenches |
| [`programs/`](programs/) | Directed, seeded-random and fault programs, expected outcomes and reference traces |
| [`tools/`](tools/) | Python test generation, ISA reference and result utilities |
| [`scripts/`](scripts/) | Reproducible simulation, synthesis and FPGA implementation flows |
| [`reports/`](reports/) | Open-source EDA reports, timing data, logs and VCDs |
| [`build_vivado/`](build_vivado/) | Recorded Vivado/XSim implementation and regression artifacts |
| [`docs/`](docs/) | Design details, engineering methodology and verification evidence |

## Technologies

SystemVerilog · RISC-V RV32I · CPU Microarchitecture · RTL Design · Pipelining · Hazard Detection & Forwarding · AXI4-Lite · APB4 · MMIO · SystemVerilog Assertions · Python · Verilator · Icarus Verilog · Vivado · XSim · FPGA · Yosys · nextpnr · Static Timing Analysis

**Scope:** Educational CPU/SoC RTL implementing a verified RV32I subset with diagnostic fault handling. The design was developed with AI assistance from a supplied reference archive; see the [engineering review](docs/engineering_notes.md). Relevant standards and tool references: [RISC-V ISA](https://docs.riscv.org/reference/isa/unpriv/rv32.html) · [Vivado timing analysis](https://docs.amd.com/r/en-US/ug835-vivado-tcl-commands/report_timing_summary).
