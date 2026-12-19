`timescale 1ns/1ps
module tb_demo_top;
 reg clk=0,rst=1;always #5 clk=~clk;
 wire [7:0] led;wire halted;wire [2:0] fault_code;
 rv32_demo_top dut(.clk(clk),.rst(rst),.led(led),.halted(halted),.fault_code(fault_code));
 initial begin
  repeat(4) @(negedge clk);rst=0;
  wait(halted);#1;
  if(led!==8'h08||fault_code!==0) $fatal(1,"Demo expected LED=08, fault=0; got %h %h",led,fault_code);
  $display("PASS demo led=%02x fault=%0d",led,fault_code);$finish;
 end
 initial begin #100000;$fatal(1,"Demo watchdog timeout");end
endmodule
