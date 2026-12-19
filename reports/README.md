# Run artifacts

[Engineering results](../docs/verification_results.md) describes the measurement conditions, limitations and the path to reproduce each result.

- `summary.json` and `regression.csv` contain the Verilator reference-model results. Adjacent logs contain the simulator's PASS lines and build diagnostics. `icarus/` contains the independent four-state run.
- `directed.vcd` and `bridge.vcd` are the simulator traces. `bridge_waveform.png` plots the first write from the bridge VCD.
- `baseline/` contains fresh results for the original RTL under the same tools. The original bridge watchdog failure under the expanded bench is the negative control.
- `fpga/` contains the revised Yosys Xilinx family mapping and nextpnr ECP5 route data. The synthesis logs include the structural checks. The raw endpoint timing JSON and routed SDF back the calculated single-clock WNS and TNS in `ecp5_setup_summary.json`.
- `fpga/target50/` contains the separately constrained ECP5 run at 50 MHz.
