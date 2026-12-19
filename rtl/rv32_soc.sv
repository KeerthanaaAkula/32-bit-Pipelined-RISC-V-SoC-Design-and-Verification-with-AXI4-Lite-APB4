// Harvard educational SoC. ROM and local RAM are separate address spaces.
// Data RAM 0x00000000..RAM_WORDS*4-1; MMIO 0x40000000..0x40000fff.
module rv32_soc #(
 parameter ROM_WORDS=1024, RAM_WORDS=256,
 parameter ROM_FILE="programs/demo.hex", parameter SERIAL=0, parameter APB_WAIT=2
)(
 input wire clk,rst,
 output wire [31:0] gpio,
 output wire halted,output wire [2:0] fault_code,output wire [31:0] fault_pc,
 output wire[31:0] cycle_count,retired_count,load_stalls,memory_stalls,redirects,
 output wire retire_valid,retire_we,output wire[31:0] retire_pc,retire_insn,retire_data,
 output wire[4:0] retire_rd
);
 wire [31:0] iaddr,irdata,addr,wdata,rd;
 wire req,wr,done,err; wire[3:0] strb;
 localparam ROM_BITS=(ROM_WORDS>1)?$clog2(ROM_WORDS):1;
 localparam RAM_BITS=(RAM_WORDS>1)?$clog2(RAM_WORDS):1;
 reg [31:0] rom [0:ROM_WORDS-1], ram[0:RAM_WORDS-1];
 integer i,j;
 initial begin
  for(i=0;i<ROM_WORDS;i=i+1) rom[i]=32'h00000000;
  if(ROM_FILE!="") $readmemh(ROM_FILE,rom);
 end
 wire in_rom=(iaddr<ROM_WORDS*4)&&(iaddr[1:0]==0);
 wire [ROM_BITS-1:0] rom_index=(ROM_WORDS==1)?'0:iaddr[ROM_BITS+1:2];
 assign irdata=in_rom?rom[rom_index]:32'h0;
 wire in_ram=addr<RAM_WORDS*4;
 wire in_mmio=(addr[31:12]==20'h40000);
 wire [RAM_BITS-1:0] ram_index=(RAM_WORDS==1)?'0:addr[RAM_BITS+1:2];
 wire [31:0] mmio_rd; wire mmio_done,mmio_err;
 assign done=req&&(in_mmio?mmio_done:1'b1);
 assign err=req&&(in_mmio?mmio_err:!in_ram);
 assign rd=in_ram?ram[ram_index]:in_mmio?mmio_rd:32'd0;
 // RAM contents intentionally unspecified after reset. Software initializes
 // each word before loading it; tests check this rule. No reset clearing tree.
 always @(posedge clk)
  if(!rst&&req&&wr&&in_ram)
   for(j=0;j<4;j=j+1)
    if(strb[j]) ram[ram_index][j*8+:8]<=wdata[j*8+:8];

 rv32_pipeline #(.SERIAL(SERIAL)) cpu(.clk(clk),.rst(rst),.imem_addr(iaddr),.imem_rdata(irdata),
  .dmem_valid(req),.dmem_write(wr),.dmem_addr(addr),.dmem_wdata(wdata),.dmem_wstrb(strb),
  .dmem_ready(done),.dmem_rdata(rd),.dmem_error(err),.halted(halted),.fault_code(fault_code),
  .fault_pc(fault_pc),.cycle_count(cycle_count),.retired_count(retired_count),
  .load_stalls(load_stalls),.memory_stalls(memory_stalls),.redirects(redirects),
  .retire_valid(retire_valid),.retire_we(retire_we),.retire_pc(retire_pc),
  .retire_insn(retire_insn),.retire_data(retire_data),.retire_rd(retire_rd));

 wire awvalid,awready,wvalid,wready,bvalid,bready,arvalid,arready,rvalid,rready;
 wire [31:0] awaddr,axidata,araddr,rdata,paddr,pwdata,prdata;
 wire [3:0] wstrb,pstrb; wire [1:0] bresp,rresp;
 wire psel,penable,pwrite,pready,pslverr;
 rv32_axi_master master(.clk(clk),.rst(rst),.req(req&&in_mmio),.wr(wr),.addr(addr),
  .data(wdata),.strb(strb),.done(mmio_done),.err(mmio_err),.rd(mmio_rd),
  .awvalid(awvalid),.awready(awready),.awaddr(awaddr),.wvalid(wvalid),.wready(wready),
  .wdata(axidata),.wstrb(wstrb),.bvalid(bvalid),.bready(bready),.bresp(bresp),
  .arvalid(arvalid),.arready(arready),.araddr(araddr),.rvalid(rvalid),.rready(rready),.rresp(rresp),.rdata(rdata));
 axi_lite_apb_bridge bridge(.clk(clk),.rst(rst),.awvalid(awvalid),.awready(awready),.awaddr(awaddr),
  .wvalid(wvalid),.wready(wready),.wdata(axidata),.wstrb(wstrb),
  .bvalid(bvalid),.bready(bready),.bresp(bresp),.arvalid(arvalid),.arready(arready),.araddr(araddr),
  .rvalid(rvalid),.rready(rready),.rresp(rresp),.rdata(rdata),.psel(psel),.penable(penable),
  .pwrite(pwrite),.paddr(paddr),.pwdata(pwdata),.pstrb(pstrb),.pready(pready),.pslverr(pslverr),.prdata(prdata));
 apb_gpio #(.WAIT_CYCLES(APB_WAIT)) periph(.clk(clk),.rst(rst),.psel(psel),.penable(penable),
  .pwrite(pwrite),.paddr(paddr),.pwdata(pwdata),.pstrb(pstrb),.pready(pready),.pslverr(pslverr),.prdata(prdata),.gpio(gpio));
endmodule
