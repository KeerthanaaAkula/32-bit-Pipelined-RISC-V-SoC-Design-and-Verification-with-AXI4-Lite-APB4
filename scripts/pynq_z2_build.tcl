# Standalone PYNQ-Z2 PL implementation.
set root [file normalize [file join [file dirname [info script]] ..]]
cd $root
set out [file join $root build_vivado pynq_z2]
file mkdir $out
read_verilog -sv [lsort [glob rtl/*.sv]]
read_xdc scripts/pynq_z2.xdc
synth_design -top pynq_z2_top -part xc7z020clg400-1
# MMCM LOCKED asynchronously asserts the reset synchronizer.
set_false_path -from [get_pins clock_mmcm/LOCKED]
opt_design
place_design
route_design
report_timing_summary -delay_type min_max -report_unconstrained -file [file join $out timing.rpt]
report_drc -file [file join $out drc.rpt]
report_utilization -file [file join $out utilization.rpt]
write_checkpoint -force [file join $out routed.dcp]
write_bitstream -force [file join $out pynq_z2_demo.bit]
puts "PYNQ_Z2_BUILD_COMPLETED: $out"