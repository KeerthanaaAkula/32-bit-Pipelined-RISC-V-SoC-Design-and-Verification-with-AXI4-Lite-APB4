// Converts one blocking core MMIO request to a single AXI4-Lite transfer.
// Independent AW/W handshakes; completion is the B or R channel handshake.
module rv32_axi_master(
 input wire clk,rst,req,wr,input wire [31:0] addr,data,input wire[3:0] strb,
 output wire done,err,output wire[31:0] rd,
 output wire awvalid,input wire awready,output reg[31:0] awaddr,
 output wire wvalid,input wire wready,output reg[31:0] wdata,output reg[3:0] wstrb,
 input wire bvalid,output wire bready,input wire[1:0] bresp,
 output wire arvalid,input wire arready,output reg[31:0] araddr,
 input wire rvalid,output wire rready,input wire[1:0] rresp,input wire[31:0] rdata
);
 localparam IDLE=0,WRITE=1,READ=2;
 (* fsm_encoding = "none" *) reg [1:0] state;
 reg aw_pending,w_pending,ar_pending;
 wire [31:0] word_addr=addr & 32'hffff_fffc;
 assign awvalid=(state==WRITE)&&aw_pending;
 assign wvalid=(state==WRITE)&&w_pending;
 assign bready=(state==WRITE)&&!aw_pending&&!w_pending;
 assign arvalid=(state==READ)&&ar_pending;
 assign rready=(state==READ)&&!ar_pending;
 assign done=(bvalid&&bready)||(rvalid&&rready);
 assign err=(state==WRITE)?(bresp!=0):(rresp!=0);
 assign rd=rdata;
 always @(posedge clk) begin
  if(rst) begin
   state<=IDLE; aw_pending<=0; w_pending<=0; ar_pending<=0;
   awaddr<=0; araddr<=0; wdata<=0; wstrb<=0;
  end else begin
   case(state)
    IDLE: if(req) begin
     if(wr) begin state<=WRITE; awaddr<=word_addr; wdata<=data; wstrb<=strb; aw_pending<=1; w_pending<=1; end
     else begin state<=READ; araddr<=word_addr; ar_pending<=1; end
    end
    WRITE: begin
     if(awvalid&&awready) aw_pending<=0;
     if(wvalid&&wready) w_pending<=0;
     if(bvalid&&bready) state<=IDLE;
    end
    READ: begin
     if(arvalid&&arready) ar_pending<=0;
     if(rvalid&&rready) state<=IDLE;
    end
    default: state<=IDLE;
   endcase
  end
 end
endmodule
