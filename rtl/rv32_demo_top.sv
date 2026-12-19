// Synthesis top; no board-specific pinout is assumed. Route out of context.
module rv32_demo_top #(
 parameter ROM_FILE="programs/demo.hex",
 parameter SERIAL=0
)(input wire clk,rst,output wire[7:0] led,output wire halted,output wire[2:0] fault_code);
 wire [31:0] gpio;
 rv32_soc #(.ROM_FILE(ROM_FILE),.SERIAL(SERIAL)) soc(.clk(clk),.rst(rst),.gpio(gpio),
  .halted(halted),.fault_code(fault_code),.fault_pc(),.cycle_count(),.retired_count(),
  .load_stalls(),.memory_stalls(),.redirects(),.retire_valid(),.retire_we(),
  .retire_pc(),.retire_insn(),.retire_data(),.retire_rd());
 assign led=gpio[7:0];
endmodule
