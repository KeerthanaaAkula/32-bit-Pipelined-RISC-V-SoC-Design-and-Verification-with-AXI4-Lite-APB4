// Single-outstanding AXI4-Lite slave to 32-bit APB4 master.
// Buffers AW and W separately, serializes APB accesses, holds responses
// under backpressure, maps PSLVERR to SLVERR. Both buses share clk and reset.
module axi_lite_apb_bridge(
 input wire clk,rst,
 input wire awvalid,output wire awready,input wire [31:0] awaddr,
 input wire wvalid,output wire wready,input wire [31:0] wdata,input wire [3:0] wstrb,
 output reg bvalid,input wire bready,output reg [1:0] bresp,
 input wire arvalid,output wire arready,input wire [31:0] araddr,
 output reg rvalid,input wire rready,output reg [1:0] rresp,output reg [31:0] rdata,
 output wire psel,penable,output reg pwrite,output reg[31:0] paddr,pwdata,
 output reg[3:0] pstrb,input wire pready,pslverr,input wire[31:0] prdata
);
 localparam IDLE=3'd0,SETUP=3'd1,ACCESS=3'd2,BRESP=3'd3,RRESP=3'd4;
 (* fsm_encoding = "none" *) reg[2:0] state;
 reg got_aw,got_w,got_ar;
 reg[31:0] saved_aw,saved_w,saved_ar;
 reg[3:0] saved_strb;
 assign awready=(state==IDLE)&&!got_aw&&!rst;
 assign wready=(state==IDLE)&&!got_w&&!rst;
 // READY depends on registered state, with no path from AXI VALID inputs.
 assign arready=(state==IDLE)&&!got_ar&&!rst;
 assign psel=(state==SETUP)||(state==ACCESS);
 assign penable=(state==ACCESS);
 always @(posedge clk) begin
  if(rst) begin
   state<=IDLE; got_aw<=0; got_w<=0; got_ar<=0;
   saved_aw<=0;saved_w<=0;saved_ar<=0;saved_strb<=0;
   bvalid<=0;bresp<=0;rvalid<=0;rresp<=0;rdata<=0;
   pwrite<=0;paddr<=0;pwdata<=0;pstrb<=0;
  end else begin
   case(state)
    IDLE: begin
     if(awvalid&&awready) begin saved_aw<=awaddr;got_aw<=1; end
     if(wvalid&&wready) begin saved_w<=wdata;saved_strb<=wstrb;got_w<=1; end
     // Complete an already accepted read first. An incomplete write can
     // remain buffered across the read without blocking it.
     if(got_ar) begin
      paddr<=saved_ar;pwdata<=0;pstrb<=0;pwrite<=0;
      got_ar<=0;state<=SETUP;
     end else if(got_aw&&got_w) begin
      paddr<=saved_aw;pwdata<=saved_w;pstrb<=saved_strb;pwrite<=1;
      got_aw<=0;got_w<=0;state<=SETUP;
      if(arvalid&&arready) begin saved_ar<=araddr;got_ar<=1; end
     end else if(arvalid&&arready) begin
      paddr<=araddr;pwdata<=0;pstrb<=0;pwrite<=0;state<=SETUP;
     end
    end
    SETUP: state<=ACCESS;
    ACCESS: if(pready) begin
     if(pwrite) begin bresp<=pslverr?2'b10:2'b00;bvalid<=1;state<=BRESP; end
     else begin rresp<=pslverr?2'b10:2'b00;rdata<=prdata;rvalid<=1;state<=RRESP; end
    end
    BRESP: if(bvalid&&bready) begin bvalid<=0;state<=IDLE;end
    RRESP: if(rvalid&&rready) begin rvalid<=0;state<=IDLE;end
    default:state<=IDLE;
   endcase
  end
 end
endmodule
