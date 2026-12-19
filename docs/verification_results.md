# RV32I SoC verification and FPGA results

The uploaded project passed its 23 original CPU tests on a fresh baseline run. The revised copy passed 29 CPU tests in Verilator and Icarus Verilog. The revised design uses fewer logic and flip-flop primitives in Yosys 7-series mapping, and its ECP5 implementation meets the 50 MHz setup constraint. The tested ECP5 routes miss the original 100 MHz constraint. Vivado/XSim and the Windows command processor were unavailable in this Linux workspace, so Artix-7 implementation, timing and DRC are pending. The uploaded ZIP is included byte for byte. No bitstream was generated or hardware programmed.

## Functional verification

| Check | Fresh result |
|---|---:|
| CPU programs, each simulator | 29 of 29 passed |
| Instruction retirements checked, each simulator | 4,126 |
| Completed stores checked, each simulator | 667 |
| Operation and branch-outcome bins in passing traces | 50 |
| Bridge transfers at 0 and 3 APB wait cycles | 22 per setting, per simulator |
| Directed workload, original and revised | 204 pipeline cycles, 556 non-overlapped cycles, 95 retirements |
| Reset and demo | Cold and warm reset passed, demo halted with LED 0x08 |

The Python ISA model supplies the retirement PC, instruction, destination and data and the completed store address, data and byte strobes. The testbench also checks GPIO, fault code, fault PC and completion counts. New CPU cases exercise register hazards, all signed and unsigned byte lanes, a misaligned JALR, an untaken branch with a misaligned target, a wrong-path ECALL and a precise MMIO fault. The separate reset bench tests warm-reset state isolation and one-word ROM and RAM boundaries.

The bridge test covers AW first, W first, concurrent AW/W, intervening reads with a partial write, a read buffered at write dispatch, strobe handling, response backpressure, reset cancellation of a partial write and APB error responses. The expanded bench timed out when run against the original bridge, which blocks a read while waiting for a missing write half. Verilator ran the SVA checks. Icarus supplied an independent four-state run of the procedural scoreboards and monitors and passed an additional four-wait-cycle case to check the counter at a power-of-two boundary. The 50 bins count demonstrated operations and branch outcomes in the reference traces.

In the bridge waveform, the first AW and W handshakes occur at 55 ns and 105 ns. APB completes at 165 ns after three wait cycles, and the B response remains valid until it is accepted at 215 ns. The full `reports/bridge.vcd` and `reports/directed.vcd` are raw Verilator traces. `reports/bridge_waveform.png` is rendered directly from the bridge VCD.

## RTL changes and measured impact

- The bridge derives AXI READY outputs from registered state and reset. A read can complete while one write half is held. An accepted read that arrives when a buffered write dispatches is saved until the write response hands off.
- The register file resets its validity bits and gates reads of unwritten registers, allowing the 32-bit data array to infer distributed RAM. The architectural x0 behavior and same-cycle WB bypass are preserved.
- The core calculates data alignment from the low two bits of `rs1 + immediate`, bypassing the full ALU select on the alignment check. The SoC uses valid index widths for depth-one memories, and the APB wait counter is sized to its configured delay.

Yosys 0.72+30 ran `synth_xilinx -family xc7 -top rv32_demo_top -flatten -noiopad -noclkbuf` on both versions. The top uses the fixed demo ROM and exports GPIO and halt signals. These are mapped primitive counts.

| Xilinx 7-series primitives | Original | Revised |
|---|---:|---:|
| Logic LUT2–LUT6 | 1,597 | 1,261 |
| FDRE | 1,282 | 787 |
| RAM32M | 0 | 12 |
| RAMB18E1 / RAMB36E1 | 1 / 1 | 1 / 1 |
| CARRY4 | 74 | 62 |
| DSP48E1 | 0 | 0 |

## Routed ECP5 timing

Yosys synthesized the same demo top for Lattice LFE5U-25F-6, CABGA256. nextpnr-ecp5 0.11.1-207-gb6726e72 placed and routed each version out of context with seed 1. This run measures on-chip, same-edge setup timing for the single clock. The 50 MHz run is a separate experiment and uses the same RTL and seed. The Vivado project's target remains 100 MHz.

| Build | Target | Routed Fmax | Setup WNS | Setup TNS | Failing setup endpoints |
|---|---:|---:|---:|---:|---:|
| Original | 100 MHz | 49.39 MHz | −10.248 ns | −2,577.880 ns | 448 |
| Revised | 100 MHz | 56.11 MHz | −7.823 ns | −2,014.660 ns | 393 |
| Revised | 50 MHz | 56.11 MHz | +2.177 ns | 0.000 ns | 0 |

The original worst path ran from write-back forwarding through the ALU and fetch control to the instruction ROM. In the revised run, the longest path starts at `mem_we` and passes through EX forwarding, the unsigned branch comparison and fetch control before reaching an instruction-ROM address input. Its delay is 17.823 ns, of which the route log reports about 11.60 ns in routing.

The tool reports the path and achieved Fmax. `tools/summarize_ecp5.py` uses each endpoint's maximum arrival time from the nextpnr JSON and its setup limit from the routed SDF. It subtracts both from the target period, takes the worst endpoint slack and sums the negative endpoint slacks once per endpoint. The script cross-checks that the worst endpoint delay agrees with nextpnr's Fmax within 1 ps. The board clock tree, I/O timing, hold closure and Vivado DRC require their own evidence. [nextpnr timing analyzer](https://github.com/YosysHQ/nextpnr/blob/b6726e72/common/kernel/timing.cc)

The routed ECP5 counts were 3,249 → 2,488 TRELLIS_COMB, 1,281 → 786 TRELLIS_FF, and three DP16KD in both versions. Yosys `check -assert` reported zero structural problems for the two architectures. nextpnr completed routing with zero tool errors. The 100 MHz runs logged setup violations. The 50 MHz run passed the reported setup constraint.

## Windows Vivado status

The batch runner resolves all four executables, creates a fresh output directory and checks each simulator PASS marker. The directed CPU and bridge XSim runs request WDB waveforms. The Vivado Tcl flow writes post-synthesis and post-route utilization, timing including WNS and TNS, constraint coverage and DRC reports, plus checkpoints and route status. The configured default part is `xc7a35tcpg236-1` with a 10 ns clock. A Windows Vivado execution and a device-specific timing result remain to be verified. [AMD Vivado timing summary](https://docs.amd.com/r/en-US/ug835-vivado-tcl-commands/report_timing_summary)

## Reproduction

The runs used Verilator 5.055 devel (v5.054-660-gae4ea92eb), Icarus Verilog 14.0 devel, Yosys 0.72+30 and nextpnr-ecp5 0.11.1-207-gb6726e72 from OSS CAD Suite 2026-12-18. Run the commands from the revised project directory.

```sh
bash scripts/run_verilator.sh
bash scripts/run_iverilog.sh
bash scripts/run_open_fpga.sh
ECP5_FREQ_MHZ=50 bash scripts/run_open_fpga.sh build/open_fpga_50
```

Use the measured results with the tested device, tool and constraint when discussing this work. The retirement scoreboard, split AXI channels and memory-inference change provide concrete RTL design and debugging examples for a hardware interview.
