# PYNQ-Z2 PL pins: see board master XDC and user manual.
foreach {port pin} {
clk125 H16 btn_reset D19 sw_bank M20
{led[0]} R14 {led[1]} P14 {led[2]} N16 {led[3]} M14
{fault_rgb[0]} L15 {fault_rgb[1]} G17 {fault_rgb[2]} N15
halted_led L14
} {
set_property PACKAGE_PIN $pin [get_ports $port]
}
set_property IOSTANDARD LVCMOS33 [get_ports *]
create_clock -name sys125 -period 8.000 [get_ports clk125]
# Human inputs and LED outputs are asynchronous, not timed interfaces.
set_false_path -from [get_ports {btn_reset sw_bank}]
set_false_path -to [all_outputs]