#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
out="${1:-build/open_fpga}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
yosys_exec="${YOSYS:-yosys}"
nextpnr_exec="${NEXTPNR_ECP5:-nextpnr-ecp5}"
frequency="${ECP5_FREQ_MHZ:-100}"

"$yosys_exec" -Q -p "read_verilog -sv rtl/*.sv; \
  synth_xilinx -family xc7 -top rv32_demo_top -flatten -noiopad -noclkbuf; \
  check -assert; tee -o \"$out/xc7_utilization.json\" stat -json -tech xilinx" \
  >"$out/xc7_synthesis.log" 2>&1
"$yosys_exec" -Q -p "read_verilog -sv rtl/*.sv; \
  synth_ecp5 -top rv32_demo_top -json \"$out/ecp5_netlist.json\"; check -assert" \
  >"$out/ecp5_synthesis.log" 2>&1
"$nextpnr_exec" --25k --package CABGA256 --speed 6 --out-of-context \
  --json "$out/ecp5_netlist.json" --freq "$frequency" --seed 1 --timing-allow-fail \
  --detailed-timing-report --report "$out/ecp5_timing.json" \
  --sdf "$out/ecp5_routed.sdf" --write "$out/ecp5_routed.json" \
  >"$out/ecp5_route.log" 2>&1
python3 tools/summarize_ecp5.py "$out/ecp5_timing.json" "$out/ecp5_routed.sdf" \
  | tee "$out/ecp5_setup_summary.json"
