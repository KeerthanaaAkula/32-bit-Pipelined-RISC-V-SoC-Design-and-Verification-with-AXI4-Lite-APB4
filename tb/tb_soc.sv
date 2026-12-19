`timescale 1ns/1ps
module tb_soc;
 parameter SERIAL=0;
 reg clk=0,rst=1;
 always #5 clk=~clk;
 wire [31:0] gpio,pc,cycles,retired,load_stalls,memory_stalls,redirects,tpc,tins,tdata;
 wire halted,tvalid,twe; wire[2:0] fault_code;wire[4:0] trd;
 rv32_soc #(.ROM_FILE(""),.SERIAL(SERIAL)) dut(.clk(clk),.rst(rst),.gpio(gpio),
 .halted(halted),.fault_code(fault_code),.fault_pc(pc),.cycle_count(cycles),.retired_count(retired),
 .load_stalls(load_stalls),.memory_stalls(memory_stalls),.redirects(redirects),
 .retire_valid(tvalid),.retire_we(twe),.retire_pc(tpc),.retire_insn(tins),.retire_data(tdata),.retire_rd(trd));
 string case_dir;
 integer trace_fd,store_fd,exp_fd,n,expected_ret,expected_stores,seen_ret=0,seen_stores=0,loopcount=0;
 reg [31:0] exp_pc,exp_ins,exp_data,exp_gpio,exp_fault_pc,exp_addr,exp_wdata;
 reg [4:0] exp_rd;reg exp_we;reg[2:0] exp_fault;reg[3:0] exp_strb;
 reg in_wait=0;reg[31:0] hold_addr,hold_data;reg[4:0] hold_ctrl;
 // Protocol and architectural invariants (enabled with Verilator --assert).
`ifndef __ICARUS__
 assert property (@(posedge clk) disable iff (rst)
    (!dut.cpu.reg_valid[0] &&
     (dut.cpu.id_rs1 != 0 || dut.cpu.id_a == 0) &&
     (dut.cpu.id_rs2 != 0 || dut.cpu.id_b == 0)))
    else $fatal(1,"SVA x0");
 assert property (@(posedge clk) disable iff (rst)
    (dut.req && !dut.done) |=> (dut.req && $stable({dut.addr,dut.wr,dut.wdata,dut.strb})))
    else $fatal(1,"SVA core request stability");
`endif
 initial begin
  if(!$value$plusargs("CASE=%s",case_dir)) $fatal(1,"Supply +CASE=programs/name");
  #1; $readmemh({case_dir,"/program.hex"},dut.rom);
  trace_fd=$fopen({case_dir,"/trace.txt"},"r");store_fd=$fopen({case_dir,"/stores.txt"},"r");
  exp_fd=$fopen({case_dir,"/expected.txt"},"r");
  if(trace_fd==0||store_fd==0||exp_fd==0) $fatal(1,"Cannot open expected files");
  n=$fscanf(exp_fd,"%h %h %h %d %d",exp_fault,exp_fault_pc,exp_gpio,expected_ret,expected_stores);
  if(n!=5) $fatal(1,"Malformed expected file");
  $fclose(exp_fd);
  if($test$plusargs("WAVE")) begin $dumpfile("soc.vcd");$dumpvars(0,tb_soc); end
  repeat(4) @(negedge clk);rst=0;
  while(!halted && loopcount<100000) begin
    @(posedge clk);loopcount=loopcount+1;
    if((dut.cpu.id_rs1==0 && dut.cpu.id_a!==0) ||
       (dut.cpu.id_rs2==0 && dut.cpu.id_b!==0)) $fatal(1,"x0 not zero");
    if(in_wait && (!dut.req||dut.addr!==hold_addr||dut.wdata!==hold_data||{dut.wr,dut.strb}!==hold_ctrl))
     $fatal(1,"Memory request changed during wait");
    in_wait=dut.req&&!dut.done;hold_addr=dut.addr;hold_data=dut.wdata;hold_ctrl={dut.wr,dut.strb};
    if(dut.req&&dut.wr&&dut.done&&!dut.err) begin
     n=$fscanf(store_fd,"%h %h %h",exp_addr,exp_wdata,exp_strb);
     if(n!=3||dut.addr!==exp_addr||dut.wdata!==exp_wdata||dut.strb!==exp_strb)
       $fatal(1,"Store %0d mismatch: got %h %h %h expected %h %h %h",seen_stores,dut.addr,dut.wdata,dut.strb,exp_addr,exp_wdata,exp_strb);
     seen_stores=seen_stores+1;
    end
    #1;
    if(tvalid) begin
     n=$fscanf(trace_fd,"%h %h %d %h %h",exp_pc,exp_ins,exp_we,exp_rd,exp_data);
     if(n!=5||tpc!==exp_pc||tins!==exp_ins||twe!==exp_we||(twe&&(trd!==exp_rd||tdata!==exp_data)))
       $fatal(1,"Retire %0d mismatch: got PC=%h ins=%h we=%b rd=%d data=%h expected %h %h %b %d %h",seen_ret,tpc,tins,twe,trd,tdata,exp_pc,exp_ins,exp_we,exp_rd,exp_data);
     seen_ret=seen_ret+1;
    end
   end
   if(!halted||pc!==exp_fault_pc||fault_code!==exp_fault||gpio!==exp_gpio||
       seen_ret!=expected_ret||retired!=32'(expected_ret)||seen_stores!=expected_stores)
     $fatal(1,"Final mismatch fault=%d pc=%h gpio=%h retire=%d stores=%d",fault_code,pc,gpio,seen_ret,seen_stores);
   $display("PASS case=%s serial=%0d retired=%0d stores=%0d cycles=%0d load_stalls=%0d memory_stalls=%0d redirects=%0d fault=%0d gpio=%08x",
     case_dir,SERIAL,retired,seen_stores,cycles,load_stalls,memory_stalls,redirects,fault_code,gpio);
   $fclose(trace_fd);$fclose(store_fd);$finish;
 end
endmodule
