`timescale 1ns/1ps
module tb_soc_reset;
 reg clk=0, rst=1;
 always #5 clk=~clk;
 wire [31:0] gpio, fault_pc, retired, retire_pc, retire_data;
 wire halted, retire_valid, retire_we;
 wire [2:0] fault_code;
 wire [4:0] retire_rd;
 wire short_halted;
 wire [2:0] short_fault;
 wire [31:0] short_pc, short_retired;
 integer stores=0, entry_writes=0;

 rv32_soc #(.ROM_WORDS(9),.RAM_WORDS(1),.APB_WAIT(0),.ROM_FILE("")) dut(
  .clk(clk),.rst(rst),.gpio(gpio),.halted(halted),.fault_code(fault_code),
  .fault_pc(fault_pc),.retired_count(retired),.retire_valid(retire_valid),
  .retire_we(retire_we),.retire_pc(retire_pc),.retire_data(retire_data),
  .retire_rd(retire_rd),.cycle_count(),.load_stalls(),.memory_stalls(),
  .redirects(),.retire_insn());
 rv32_soc #(.ROM_WORDS(1),.RAM_WORDS(3),.ROM_FILE("")) short_rom(
  .clk(clk),.rst(rst),.gpio(),.halted(short_halted),.fault_code(short_fault),
  .fault_pc(short_pc),.retired_count(short_retired),.cycle_count(),.load_stalls(),
  .memory_stalls(),.redirects(),.retire_valid(),.retire_we(),.retire_pc(),
  .retire_insn(),.retire_data(),.retire_rd());

 always @(posedge clk) begin
  if(rst) begin
   stores=0;
   entry_writes=0;
  end else begin
   if(dut.req && dut.wr && dut.done && !dut.err) stores=stores+1;
   if(retire_valid && retire_pc==0) begin
    if(!retire_we || retire_rd!==5'd6 || retire_data!==0)
     $fatal(1,"x5 was visible before the first write after reset");
    entry_writes=entry_writes+1;
   end
  end
 end

 task automatic run_once;
  repeat(3) @(negedge clk);
  rst=0;
  wait(halted && short_halted);
  @(negedge clk);
  if(fault_code!==3'd4 || fault_pc!==32'd28 || retired!==32'd7 ||
     gpio!==0 || dut.periph.scratch!==32'h55 || stores!=3 || entry_writes!=1)
   $fatal(1,"Unexpected one-word RAM or reset result: fault=%d pc=%h stores=%d",
          fault_code,fault_pc,stores);
  if(short_fault!==3'd1 || short_pc!==32'd4 || short_retired!==32'd1)
   $fatal(1,"Fetch outside the one-word ROM did not fault at PC 4");
 endtask

 initial begin
  #1;
  dut.rom[0]=32'h00028333; // add x6, x5, x0
  dut.rom[1]=32'h400003b7; // lui x7, 0x40000
  dut.rom[2]=32'h0063a023; // sw x6, 0(x7)
  dut.rom[3]=32'h05500293; // addi x5, x0, 0x55
  dut.rom[4]=32'h00502023; // sw x5, 0(x0)
  dut.rom[5]=32'h00000403; // lb x8, 0(x0)
  dut.rom[6]=32'h0083a223; // sw x8, 4(x7)
  dut.rom[7]=32'h00402483; // lw x9, 4(x0) (out of range)
  dut.rom[8]=32'h0053a023; // younger store that must be squashed
  short_rom.rom[0]=32'h0040006f; // jal x0, 4 (next fetch is out of range)
  run_once();
  rst=1;
  run_once();
  $display("PASS reset cold_warm=2 one_word_ram=1 one_word_rom=1");
  $finish;
 end
 initial begin #100000; $fatal(1,"Reset test watchdog"); end
endmodule
