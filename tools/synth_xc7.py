#!/usr/bin/env python3
"""Optional open-source mapping. Requires native pyosys package (tested 0.72)."""
import os
from pathlib import Path
from pyosys import libyosys as y
root=Path(__file__).resolve().parents[1]
os.chdir(root)
(root/'build').mkdir(exist_ok=True)
y.run_pass('read_verilog -sv '+ ' '.join('rtl/'+p.name for p in sorted((root/'rtl').glob('*.sv'))))
y.run_pass('synth_xilinx -family xc7 -top rv32_demo_top -flatten -noiopad -noclkbuf')
y.run_pass('check -assert')
y.run_pass('stat -tech xilinx')
y.run_pass('write_json build/xc7.json')
print('NATIVE_SYNTH_COMPLETED')
