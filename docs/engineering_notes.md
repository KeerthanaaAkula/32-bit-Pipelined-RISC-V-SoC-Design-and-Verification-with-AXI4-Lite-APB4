# Engineering review and Qualcomm interview guide

## Block diagram and design choices

```mermaid
flowchart LR
  ROM[Instruction ROM] --> IF[IF]
  IF -->|IF/ID| ID[ID]
  ID -->|ID/EX| EX[EX / ALU]
  EX -->|EX/MEM| MEM[MEM]
  MEM -->|MEM/WB| WB[WB]
  WB --> RF[Register file]
  RF --> ID
  WB -. Operand bypass .-> EX
  MEM -. Operand bypass .-> EX
  EX -. Load-use interlock / redirect .-> IF
  MEM <--> RAM[Local data RAM]
  MEM <--> AM[AXI4-Lite master]
  AM <-->|AW W B AR R| BR[AXI4-Lite slave / APB master]
  BR <-->|PSEL PENABLE PREADY| GPIO[APB GPIO / scratch]
```

### Memory map
- Instruction addresses begin at 0; 1024 words of program ROM.
- Data RAM occupies 0x00000000–0x000003ff (256 words, independent of instruction ROM). Initialize location before reading.
- MMIO page begins at 0x40000000. GPIO at +0, scratch at +4, read-only ID at +8 (0x52563332). Other aligned locations or ID writes return SLVERR. Byte and halfword accesses are lane-qualified. The core detects unaligned halfword or word accesses before it issues a request. The low two bits of rs1 plus the immediate determine alignment directly.
- Reset is synchronous and active-high. The blocking memory interface holds a request until it receives a valid/ready completion.

### Why forwarding alone cannot resolve a load-use hazard
An ALU result is available following EX, so EX/MEM-to-EX forwarding can avoid a register-file round trip. A load result is available only when its memory request completes. The hazard detector observes source IDs and a valid EX load, holds PC and IF/ID and inserts a bubble. Additional memory latency freezes EX/MEM and preceding stages. WB is consumed once and forwarded operands are retained through a wait. Wrong-path instructions following an EX redirect are cleared using stage valid bits.

### Why AXI and APB differ
AXI-Lite write address and data travel independently; either may be accepted first. The bridge buffers both, then issues one APB setup phase (PSEL=1, PENABLE=0), followed by access (PSEL=PENABLE=1). PREADY can extend access; all controls remain stable. PSLVERR on a completed access becomes SLVERR on the correct AXI response. BVALID and RVALID stay asserted with stable payload until the corresponding READY. The bridge is shared-clock and serializes reads and writes. An accepted AW or W half may wait while an unrelated read completes. An AR accepted as a buffered write starts is saved until the B response has been consumed. APB executes one transfer at a time.

### Fault codes
| Code | Meaning |
|---|---|
| 0 | EBREAK, normal demo termination |
| 1 | Illegal or unsupported instruction encoding |
| 2 | Misaligned control-transfer target |
| 3 | Misaligned data access |
| 4 | Unmapped data address or APB slave error |
| 5 | ECALL diagnostic halt |

A faulting instruction has no retirement, memory write or architectural destination update. Younger stages are invalidated before halt; an older WB can still retire. The exception PC is exposed separately.

## Test plan and evidence
`programs/manifest.json` records operation and branch-outcome bins, expected counts and terminal states. The Python interpreter independently decodes the generated machine words and executes sequential architectural state. The SV scoreboard checks each retirement PC and instruction word, write-enable and register destination/result where applicable, and completed store address, data and byte strobes. Final GPIO, terminal fault/PC and count checks catch lost, duplicate and wrong-path side effects. The SVA checks memory-stall request stability, architectural register x0, APB phase/wait stability, and B/R response stability. Every directed/seeded case uses deterministic input. No unsupported claim of UVM/certified compliance is made.

The directed program exercises arithmetic overflow behavior, signed/unsigned comparisons, shift amounts, x0 discard, negative immediates, load-to-ALU, load-to-store, signed/unsigned byte/halfword loads, all branch conditions in both directions, a backward loop, JAL, JALR, APB byte strobes and read-only ID, and a dependent EX stage held by MMIO. Random seeds 100–109 combine data dependencies, control flow, word/byte/halfword memory access and APB accesses. Negative cases include illegal instruction, unsupported M extension, reserved shift, misaligned addresses/targets, unmapped address, APB errors and ECALL. The bridge test covers both AW/W orders, concurrent AW/W, reads over partial writes, AR buffering during write dispatch, zero strobes, APB waits, AXI backpressure, reset of pending AW and APB error propagation. The reset bench verifies architectural state after cold and warm reset, one-word RAM and fetch beyond a one-word ROM.

## How to review your local Vivado evidence

1. Run the batch and verify all 29 case PASS lines plus the bridge, reset and demo-top PASS lines. Investigate any failure before using the corresponding skill claim.
2. Open the post-synthesis utilization report. Record the exact part and tool version, LUTs, flip-flops, BRAMs, DSPs, target clock, WNS and TNS.
3. Open the routed timing summary, check both setup and hold. A positive WNS and no failing endpoints for properly constrained paths support closure at **that target**. Check unconstrained paths and DRC. Out-of-context results exclude board I/O timing and do not demonstrate real-world board operation.
4. Compare with the open-source mapping. Different mapper optimizations make different numbers expected. Do not combine Yosys counts with Vivado timing without explaining the two flows.
5. Optional board validation: obtain the exact board part, clock, reset polarity and LED pins from its official manual and constraints file; adapt reset as needed and verify all board IO. Only then run implementation, bitstream and physical demo. The included assembly should leave GPIO equal to 8.

If Vivado is missing on PATH, open its command prompt or set VIVADO_BIN. If the part is unavailable, install Xilinx 7-series device support or choose the actual part. If the local simulator rejects an assertion or syntax, keep the independent procedural check, inspect the diagnostic and adjust the equivalent assertion carefully. Do not silently disable all checks. If route or timing fails, retain the synthesis report, inspect the critical path and pipeline or reduce target frequency then rerun. No board-specific pin constraint is assumed.

## Resume wording after your own review and reproduction

**32-bit Pipelined RISC-V SoC with AMBA AXI4-Lite/APB Peripheral Integration**

*CPU Microarchitecture | RTL Design | FPGA Design | Functional Verification | SoC Integration*

- Designed a five-stage RV32I-subset processor with EX/MEM and MEM/WB forwarding, load-use interlocks, branch recovery and a blocking memory interface.
- Integrated an AXI4-Lite master and APB4 bridge with independent address/data handshakes, byte strobes, wait-state handling and memory-mapped GPIO.
- Validated 29 directed, seeded-random and fault scenarios against a sequential ISA reference model, checking 4,126 instruction retirements and 667 stores. Exercised 22 AXI4-Lite/APB transfers at each of two wait settings.

Technologies: SystemVerilog, RISC-V, AXI4-Lite, APB4, RTL Design, Functional Verification, SystemVerilog Assertions, Verilator, Yosys, FPGA.

Only include the above action verbs and counts after you have personally reviewed, run, and can explain your contributions. The project was developed with AI assistance using your supplied reference archive as a starting point for the audit. Mention the assistance and prior work where appropriate. Identify the ECP5 part and nextpnr when discussing timing. Claim Artix-7 timing or a board demonstration after reproducing the corresponding results. Do not call this Qualcomm proprietary RTL or claim production-grade silicon.

## Interview practice

- Draw the pipeline and trace the three instructions ADDI x5,5; ADDI x6,3; ADD x7,x5,x6. Identify the producer selected each cycle.
- Why is EX/MEM load forwarding insufficient? What if MEM takes eight cycles? Why does WB have to retire only once while stalled?
- How do valid bits suppress a wrong-path store after a taken branch?
- Why does the decoder distinguish signed SLT from unsigned SLTU? Why is shift amount limited to five bits?
- What does JAL save in rd? Why does JALR clear bit zero and check alignment?
- What is little-endian byte-lane selection? Explain an SB at offset 1 and how LBU and LB differ.
- How are independent AW and W handled? What would happen if the read arrived during a partial write?
- Draw APB setup/access phases and explain the effect of PREADY and PSLVERR.
- How does the scoreboard differ from a waveform-only testbench? Describe one bug it detects.
- Calculate CPI 204/95 and 556/95. Explain why the ratio is workload-specific, why the non-overlapped baseline isn't a single-cycle implementation and why cycles are not a measured MHz result.
- Explain why FPGA synthesis estimates, clock constraints, place-and-route timing and board operation are four separate levels of evidence.
