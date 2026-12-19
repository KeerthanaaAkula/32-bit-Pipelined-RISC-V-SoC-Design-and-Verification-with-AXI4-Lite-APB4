# Run in a fresh Vivado batch process. Optional tclargs: part, route, output root.
set root [file normalize [file join [file dirname [info script]] ..]]
cd $root
set part xc7a35tcpg236-1
set route 1
if {[llength $argv] >= 1} {set part [lindex $argv 0]}
if {[llength $argv] >= 2} {set route [lindex $argv 1]}
if {$route ni {0 1} || [llength $argv] > 3} {
    error {Usage: vivado -mode batch -source scripts/vivado_synth.tcl -tclargs PART 0|1 ?OUTPUT_ROOT?}
}
if {[llength [get_parts -quiet $part]] != 1} {error "FPGA part unavailable: $part. Install device support or supply the actual part."}
if {[llength $argv] == 3} {
    set output_root [file normalize [lindex $argv 2]]
} else {
    set output_root [file join $root build_vivado "run_[clock seconds]_[pid]"]
}
set out [file join $output_root synth_$part]
file mkdir $out
set rtl [lsort [glob -directory [file join $root rtl] *.sv]]
read_verilog -sv $rtl
# OOC prevents attempting board IO insertion without a verified pinout.
read_xdc [file join $root scripts clock.xdc]
synth_design -top rv32_demo_top -part $part -mode out_of_context
proc write_design_reports {out phase} {
    report_utilization -file [file join $out ${phase}_utilization.rpt]
    check_timing -verbose -file [file join $out ${phase}_check_timing.rpt]
    report_timing_summary -delay_type min_max -report_unconstrained -file [file join $out ${phase}_timing.rpt]
    report_drc -file [file join $out ${phase}_drc.rpt]
    write_checkpoint -force [file join $out ${phase}.dcp]
}
write_design_reports $out post_synth
if {$route == 1} {
    opt_design
    place_design
    route_design
    report_route_status -file [file join $out post_route_status.rpt]
    write_design_reports $out post_route
}
set fd [open [file join $out flow_completed.txt] w]
puts $fd "Vivado version: [version -short]"
puts $fd "Part: $part"
puts $fd "Target period: 10.000 ns; board IO constraints not supplied"
puts $fd "Requested route: $route. Inspect timing and DRC reports before claiming closure."
close $fd
puts "PORTFOLIO_FLOW_COMPLETED $out"
exit
