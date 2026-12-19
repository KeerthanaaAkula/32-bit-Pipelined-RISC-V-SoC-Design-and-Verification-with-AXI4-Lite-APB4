#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build reports
# Set VERILATOR to full executable path if not installed on PATH.
v="${VERILATOR:-verilator}"
"$v" --version | tee reports/verilator_version.log
python3 tools/make_tests.py
"$v" --lint-only -Wall -Wno-fatal --top-module rv32_soc rtl/*.sv >reports/lint_raw.log 2>&1

compile() {
  local name="$1" top="$2"
  shift 2
  "$v" --binary --timing -CFLAGS "-std=c++20" --assert -j "${JOBS:-4}" \
    --top-module "$top" -Wno-TIMESCALEMOD --Mdir "$PWD/build/$name" \
    "$@" rtl/*.sv "tb/$top.sv" >"reports/compile_$name.log" 2>&1
}

compile soc tb_soc --trace
: >reports/regression.log
for d in programs/*/; do
  build/soc/Vtb_soc "+CASE=${d%/}" >>reports/regression.log 2>&1
done
build/soc/Vtb_soc +CASE=programs/directed +WAVE >reports/directed.log 2>&1
mv soc.vcd reports/directed.vcd
compile bridge tb_bridge --trace
build/bridge/Vtb_bridge +WAVE >reports/bridge.log 2>&1
mv bridge.vcd reports/bridge.vcd
compile bridge_nowait tb_bridge -GAPB_WAIT=0
build/bridge_nowait/Vtb_bridge >reports/bridge_nowait.log 2>&1
compile serial tb_soc -GSERIAL=1
build/serial/Vtb_soc +CASE=programs/directed >reports/serial_directed.log 2>&1
compile reset tb_soc_reset
build/reset/Vtb_soc_reset >reports/reset.log 2>&1
compile demo tb_demo_top
build/demo/Vtb_demo_top >reports/demo.log 2>&1
python3 tools/summarize.py
