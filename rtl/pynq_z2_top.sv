// PYNQ-Z2 PL demo: 125 MHz PHY clock, 50 MHz core.
// BTN0 resets; SW0 selects the low/high GPIO nibble on LED0..3.
// RGB LED4 shows fault_code; LED5 green indicates halted.
module pynq_z2_top(
input wire clk125, input wire btn_reset, input wire sw_bank,
output wire [3:0] led, output wire [2:0] fault_rgb,
output wire halted_led
);
wire clk50_raw, clk50, feedback_raw, feedback, locked;
MMCME2_BASE #(
.CLKIN1_PERIOD(8.0), .DIVCLK_DIVIDE(1),
.CLKFBOUT_MULT_F(8.0), .CLKOUT0_DIVIDE_F(20.0)
) clock_mmcm (
.CLKIN1(clk125), .CLKFBIN(feedback), .CLKFBOUT(feedback_raw),
.CLKOUT0(clk50_raw), .LOCKED(locked), .RST(1'b0), .PWRDWN(1'b0)
);
BUFG feedback_buf (.I(feedback_raw), .O(feedback));
BUFG core_clk_buf (.I(clk50_raw), .O(clk50));
wire reset_request = btn_reset | ~locked;
(* ASYNC_REG = "TRUE" *) reg [1:0] reset_sync = 2'b11;
always @(posedge clk50 or posedge reset_request)
if (reset_request) reset_sync <= 2'b11;
else reset_sync <= {reset_sync[0], 1'b0};
(* ASYNC_REG = "TRUE" *) reg [1:0] bank_sync = 2'b00;
always @(posedge clk50) bank_sync <= {bank_sync[0], sw_bank};
wire [7:0] gpio_led;
wire halted;
wire [2:0] fault_code;
rv32_demo_top demo (.clk(clk50), .rst(reset_sync[1]),
.led(gpio_led), .halted(halted), .fault_code(fault_code));
assign led = bank_sync[1] ? gpio_led[7:4] : gpio_led[3:0];
assign fault_rgb = fault_code;
assign halted_led = halted;
endmodule