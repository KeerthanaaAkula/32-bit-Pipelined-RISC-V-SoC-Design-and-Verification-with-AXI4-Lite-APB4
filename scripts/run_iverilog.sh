#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/icarus reports/icarus
iv="${IVERILOG:-iverilog}"
vp="${VVP:-vvp}"
"$iv" -V >reports/icarus/version.log 2>&1

compile() {
  local top="$1" variant="$2"
  shift 2
  "$iv" -g2012 -Wall -s "$top" -o "build/icarus/$variant" "$@" \
    rtl/*.sv "tb/$top.sv" >"reports/icarus/compile_$variant.log" 2>&1
}

compile tb_soc soc
: >reports/icarus/regression.log
for dir in programs/*/; do
  "$vp" build/icarus/soc "+CASE=${dir%/}" >>reports/icarus/regression.log 2>&1
done
compile tb_bridge bridge
"$vp" build/icarus/bridge >reports/icarus/bridge.log 2>&1
compile tb_bridge bridge_nowait -Ptb_bridge.APB_WAIT=0
"$vp" build/icarus/bridge_nowait >reports/icarus/bridge_nowait.log 2>&1
compile tb_bridge bridge_wait4 -Ptb_bridge.APB_WAIT=4
"$vp" build/icarus/bridge_wait4 >reports/icarus/bridge_wait4.log 2>&1
compile tb_soc_reset reset
"$vp" build/icarus/reset >reports/icarus/reset.log 2>&1
compile tb_demo_top demo
"$vp" build/icarus/demo >reports/icarus/demo.log 2>&1
grep -h '^PASS ' reports/icarus/{regression,bridge,bridge_nowait,bridge_wait4,reset,demo}.log
