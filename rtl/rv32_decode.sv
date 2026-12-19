// Original educational RV32I subset decoder, active-high control signals.
module rv32_decode(
 input  wire [31:0] insn,
 output reg  [31:0] imm,
 output reg  [3:0] alu_op,
 output reg  [2:0] branch_kind,
 output reg  [1:0] jump_kind, // 1 JAL, 2 JALR
 output reg  use_rs1, use_rs2, use_imm, use_pc, reg_write, load, store,
 output reg  [2:0] mem_kind,
 output reg  stop,
 output reg  [2:0] fault
);
 localparam ADD=4'd0,SUB=4'd1,SLL=4'd2,SLT=4'd3,SLTU=4'd4,
            XOR_OP=4'd5,SRL=4'd6,SRA=4'd7,OR_OP=4'd8,AND_OP=4'd9,PASS_B=4'd10;
 wire [6:0] opcode=insn[6:0], f7=insn[31:25];
 wire [2:0] f3=insn[14:12];
 wire [31:0] imm_i={{20{insn[31]}},insn[31:20]};
 wire [31:0] imm_s={{20{insn[31]}},insn[31:25],insn[11:7]};
 wire [31:0] imm_b={{19{insn[31]}},insn[31],insn[7],insn[30:25],insn[11:8],1'b0};
 wire [31:0] imm_j={{11{insn[31]}},insn[31],insn[19:12],insn[20],insn[30:21],1'b0};
 always @* begin
  imm=0; alu_op=ADD; branch_kind=0; jump_kind=0; use_rs1=0; use_rs2=0;
  use_imm=0; use_pc=0; reg_write=0; load=0; store=0; mem_kind=f3; stop=0; fault=0;
  case(opcode)
   7'h33: begin
    use_rs1=1; use_rs2=1; reg_write=1;
    case(f3)
     0: if(f7==0) alu_op=ADD; else if(f7==7'h20) alu_op=SUB; else fault=1;
     1: begin alu_op=SLL; if(f7!=0) fault=1; end
     2: begin alu_op=SLT; if(f7!=0) fault=1; end
     3: begin alu_op=SLTU; if(f7!=0) fault=1; end
     4: begin alu_op=XOR_OP; if(f7!=0) fault=1; end
     5: if(f7==0) alu_op=SRL; else if(f7==7'h20) alu_op=SRA; else fault=1;
     6: begin alu_op=OR_OP; if(f7!=0) fault=1; end
     7: begin alu_op=AND_OP; if(f7!=0) fault=1; end
    endcase
   end
   7'h13: begin
    use_rs1=1; use_imm=1; imm=imm_i; reg_write=1;
    case(f3)
     0: alu_op=ADD;
     1: begin alu_op=SLL; if(f7!=0) fault=1; end
     2: alu_op=SLT;
     3: alu_op=SLTU;
     4: alu_op=XOR_OP;
     5: if(f7==0) alu_op=SRL; else if(f7==7'h20) alu_op=SRA; else fault=1;
     6: alu_op=OR_OP;
     7: alu_op=AND_OP;
    endcase
   end
   7'h03: begin
    use_rs1=1; use_imm=1; imm=imm_i; reg_write=1; load=1;
    if(f3!=0 && f3!=1 && f3!=2 && f3!=4 && f3!=5) fault=1;
   end
   7'h23: begin
    use_rs1=1; use_rs2=1; use_imm=1; imm=imm_s; store=1;
    if(f3>2) fault=1;
   end
   7'h63: begin
    use_rs1=1; use_rs2=1; imm=imm_b;
    case(f3)
      0: branch_kind=1; 1: branch_kind=2; 4: branch_kind=3;
      5: branch_kind=4; 6: branch_kind=5; 7: branch_kind=6;
      default: fault=1;
    endcase
   end
   7'h37: begin use_imm=1; imm={insn[31:12],12'b0}; reg_write=1; alu_op=PASS_B; end
   7'h17: begin use_imm=1; use_pc=1; imm={insn[31:12],12'b0}; reg_write=1; end
   7'h6f: begin jump_kind=1; imm=imm_j; reg_write=1; end
   7'h67: begin jump_kind=2; imm=imm_i; use_rs1=1; reg_write=1; if(f3!=0) fault=1; end
   7'h0f: begin // blocking in-order memory, FENCE has no additional effect
    if(f3!=0) fault=1;
   end
   7'h73: begin
    if(insn==32'h00100073) stop=1; // educational terminal marker EBREAK
    else if(insn==32'h00000073) fault=5; // ECALL diagnostic halt
    else fault=1;
   end
   default: fault=1;
  endcase
  if(fault!=0) begin stop=1; reg_write=0; load=0; store=0; branch_kind=0; jump_kind=0; end
 end
endmodule
