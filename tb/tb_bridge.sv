`timescale 1ns/1ps
module tb_bridge;
 parameter integer unsigned APB_WAIT=3;
 reg clk=0,rst=1;always #5 clk=~clk;
 reg awvalid=0,wvalid=0,arvalid=0,bready=0,rready=0;
 reg[31:0] awaddr=0,wdata=0,araddr=0;
 reg[3:0] wstrb=0;
 wire awready,wready,arready,bvalid,rvalid;wire[1:0] bresp,rresp;wire[31:0] rdata;
 wire psel,penable,pwrite,pready,pslverr;wire[31:0] paddr,pwdata,prdata,gpio;wire[3:0] pstrb;
 localparam [31:0] BASE=32'h40000000;
 axi_lite_apb_bridge dut(.*);
 apb_gpio #(.WAIT_CYCLES(APB_WAIT)) peripheral(.clk(clk),.rst(rst),.psel(psel),.penable(penable),
 .pwrite(pwrite),.paddr(paddr),.pwdata(pwdata),.pstrb(pstrb),.pready(pready),.pslverr(pslverr),.prdata(prdata),.gpio(gpio));
 integer completes=0,writes=0,reads=0,waits=0;
 reg waiting=0,setup=0;reg[68:0] held;
 always @(posedge clk) if(rst) begin
  waiting=0; setup=0;
 end else begin
  if(penable&&!psel) $fatal(1,"PENABLE without PSEL");
  if((setup||waiting)&&(!psel||!penable||{paddr,pwdata,pstrb,pwrite}!==held))
    $fatal(1,"APB controls changed between setup and completion");
  setup=psel&&!penable;
  waiting=psel&&penable&&!pready;
  held={paddr,pwdata,pstrb,pwrite};
  if(waiting) waits=waits+1;
  if(psel&&penable&&pready) begin
    if(!pwrite && pstrb!==0) $fatal(1,"APB read asserted write strobes");
    completes=completes+1;
    if(pwrite) writes=writes+1;else reads=reads+1;
  end
 end
 task automatic send_aw(input [31:0] addr,input integer delay);
  repeat(delay) @(negedge clk);
  @(negedge clk);awaddr=addr;awvalid=1;
  do @(posedge clk);while(!awready);
  @(negedge clk);awvalid=0;
 endtask
 task automatic send_w(input [31:0] data,input[3:0] strb,input integer delay);
  repeat(delay) @(negedge clk);
  @(negedge clk);wdata=data;wstrb=strb;wvalid=1;
  do @(posedge clk);while(!wready);
  @(negedge clk);wvalid=0;
 endtask
 task automatic take_b(input[1:0] expected);
  wait(bvalid);@(negedge clk);
  repeat(4) begin
   if(!bvalid||bresp!==expected) $fatal(1,"B response/backpressure mismatch");
   @(negedge clk);
  end
  bready=1;@(posedge clk);@(negedge clk);bready=0;
  if(bvalid) $fatal(1,"Duplicate B response");
 endtask
 task automatic write_tx(input[31:0] addr,data,input[3:0] strb,input integer aw_delay,w_delay,input[1:0] expected);
  fork
   begin send_aw(addr,aw_delay); end
   begin send_w(data,strb,w_delay); end
  join
  take_b(expected);
 endtask
 task automatic send_ar(input[31:0] addr);
  @(negedge clk);araddr=addr;arvalid=1;
  do @(posedge clk);while(!arready);
  @(negedge clk);arvalid=0;
 endtask
 task automatic take_r(input[31:0] expected,input[1:0] resp);
  wait(rvalid);@(negedge clk);
  repeat(4) begin
   if(!rvalid||rresp!==resp||rdata!==expected) $fatal(1,"R response/backpressure mismatch got=%h:%h expected=%h:%h",rresp,rdata,resp,expected);
   @(negedge clk);
  end
  rready=1;@(posedge clk);@(negedge clk);rready=0;
  if(rvalid) $fatal(1,"Duplicate R response");
 endtask
 task automatic read_tx(input[31:0] addr,input[31:0] expected,input[1:0] resp);
  send_ar(addr);
  take_r(expected,resp);
 endtask
 // APB and AXI response stability SVA, in addition to transaction scoreboard.
`ifndef __ICARUS__
 assert property (@(posedge clk) disable iff (rst) penable |-> psel)
    else $fatal(1,"SVA APB phase");
 assert property (@(posedge clk) disable iff (rst)
    (psel && penable && !pready) |=> (psel && penable && $stable({paddr,pwrite,pwdata,pstrb})))
    else $fatal(1,"SVA APB wait stability");
 assert property (@(posedge clk) disable iff (rst)
    (bvalid && !bready) |=> (bvalid && $stable(bresp)))
    else $fatal(1,"SVA B stability");
 assert property (@(posedge clk) disable iff (rst)
    (rvalid && !rready) |=> (rvalid && $stable({rdata,rresp})))
    else $fatal(1,"SVA R stability");
`endif
 initial if($test$plusargs("WAVE")) begin
  $dumpfile("bridge.vcd"); $dumpvars(0,tb_bridge);
 end
 initial begin
  repeat(4) @(negedge clk);rst=0;
  write_tx(BASE,32'h12345678,4'hf,0,5,0); // AW before W
  read_tx(BASE,32'h12345678,0);
  write_tx(BASE,32'hdeadbeef,4'b0101,5,0,0); // W before AW, partial mask
  read_tx(BASE,32'h12ad56ef,0);
  write_tx(BASE+4,32'habcdef01,4'hf,0,0,0); // simultaneous
  read_tx(BASE+4,32'habcdef01,0);
  write_tx(BASE+4,32'hffffffff,4'h0,0,0,0);
  read_tx(BASE+4,32'habcdef01,0);
  read_tx(BASE+8,32'h52563332,0);
  write_tx(BASE+8,32'h11111111,4'hf,0,0,2); // read-only
  read_tx(BASE+8,32'h52563332,0);
  read_tx(BASE+12,0,2);
  write_tx(BASE+12,32'h22222222,4'hf,0,0,2);

  // An AW or W half can wait while an unrelated read completes.
  send_aw(BASE,0);
  read_tx(BASE,32'h12ad56ef,0);
  send_w(32'h76543210,4'hf,0);
  take_b(0);
  send_w(32'hfedcba98,4'hf,0);
  read_tx(BASE,32'h76543210,0);
  send_aw(BASE,0);
  take_b(0);

  // AR arrives as the already buffered write dispatches. The captured
  // address must survive B backpressure and later changes on the input.
  fork
   begin send_aw(BASE,0); end
   begin send_w(32'h13579bdf,4'hf,0); end
  join
  araddr=BASE;arvalid=1;
  @(posedge clk);
  if(!arready) $fatal(1,"AR not accepted alongside buffered write");
  @(negedge clk);arvalid=0;araddr=BASE+8;
  take_b(0);
  take_r(32'h13579bdf,0);

  // Reset discards an unmatched AW. A post-reset W may pair only with
  // a fresh AW. Reading the old destination checks for a ghost transfer.
  send_aw(BASE,0);
  rst=1;
  repeat(2) @(negedge clk);
  rst=0;
  send_w(32'h2468ace0,4'hf,0);
  read_tx(BASE,0,0);
  send_aw(BASE+4,0);
  take_b(0);
  read_tx(BASE+4,32'h2468ace0,0);
  if(completes!=22||writes!=10||reads!=12||waits!=22*APB_WAIT||gpio!=0)
   $fatal(1,"Transaction counts wrong c=%d w=%d r=%d waits=%d",completes,writes,reads,waits);
  $display("PASS bridge transfers=%0d writes=%0d reads=%0d apb_wait_cycles=%0d configured_wait=%0d gpio=%08x",completes,writes,reads,waits,APB_WAIT,gpio);
  $finish;
 end
 initial begin #100000;$fatal(1,"Bridge watchdog timeout");end
endmodule
