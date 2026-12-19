// Register-mapped educational peripheral with configurable APB wait cycles.
module apb_gpio #(
 parameter [31:0] BASE=32'h40000000,
 parameter integer unsigned WAIT_CYCLES=2
)(
 input wire clk,rst,psel,penable,pwrite,
 input wire[31:0] paddr,pwdata,input wire[3:0] pstrb,
 output wire pready,pslverr,output reg[31:0] prdata,output reg[31:0] gpio
);
 localparam integer WAIT_BITS=(WAIT_CYCLES==0)?1:$clog2(33'd1+WAIT_CYCLES);
 localparam [WAIT_BITS-1:0] WAIT_LIMIT=WAIT_BITS'(WAIT_CYCLES);
 reg [WAIT_BITS-1:0] wait_count;
 reg [31:0] scratch;
 wire is_gpio=paddr==BASE, is_scratch=paddr==BASE+4,is_id=paddr==BASE+8;
 wire valid_addr=is_gpio||is_scratch||is_id;
 assign pready=psel&&penable&&(wait_count==WAIT_LIMIT);
 assign pslverr=pready&&(!valid_addr||(pwrite&&is_id));
 always @* begin
  if(is_gpio) prdata=gpio;
  else if(is_scratch) prdata=scratch;
  else if(is_id) prdata=32'h52563332; // "RV32"
  else prdata=0;
 end
 integer i;
 always @(posedge clk) begin
  if(rst) begin gpio<=0;scratch<=0;wait_count<=0;end
  else begin
   if(!psel || !penable || pready) wait_count<=0;
   else wait_count<=wait_count+1;
   if(pready && pwrite && !pslverr)
    for(i=0;i<4;i=i+1) if(pstrb[i]) begin
     if(is_gpio) gpio[8*i+:8]<=pwdata[8*i+:8];
     if(is_scratch) scratch[8*i+:8]<=pwdata[8*i+:8];
    end
  end
 end
endmodule
