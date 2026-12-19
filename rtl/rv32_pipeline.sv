// Five-stage in-order RV32I subset core.
// imem is combinational, byte addressed; dmem holds request until ready completion.
// Data read is an aligned 32-bit little-endian word. wstrb qualifies bytes.
// Fault/EBREAK terminates this educational core; no privileged trap handler.
module rv32_pipeline #(
 parameter [31:0] RESET_PC=32'h0,
 parameter SERIAL=0 // optional non-overlapped pipeline baseline, NOT a single-cycle CPU
)(
 input wire clk, rst,
 output wire [31:0] imem_addr, input wire [31:0] imem_rdata,
 output wire dmem_valid, dmem_write, output wire [31:0] dmem_addr,dmem_wdata,
 output wire [3:0] dmem_wstrb, input wire dmem_ready,
 input wire [31:0] dmem_rdata, input wire dmem_error,
 output reg halted, output reg [2:0] fault_code, output reg [31:0] fault_pc,
 output reg [31:0] cycle_count, retired_count, load_stalls, memory_stalls, redirects,
 output reg retire_valid, retire_we, output reg [31:0] retire_pc,retire_insn,retire_data,
 output reg [4:0] retire_rd
);
 reg [31:0] pc;
 reg [31:0] regs[0:31];
 reg [31:0] reg_valid;
 reg if_v; reg [31:0] if_pc,if_insn;
 reg ex_v; reg [31:0] ex_pc,ex_insn,ex_rs1val,ex_rs2val,ex_imm;
 reg [4:0] ex_rs1,ex_rs2,ex_rd;
 reg [3:0] ex_op; reg [2:0] ex_branch,ex_mkind,ex_fault;
 reg [1:0] ex_jump;
 reg ex_use1,ex_use2,ex_useimm,ex_usepc,ex_we,ex_load,ex_store,ex_stop;
 reg mem_v; reg [31:0] mem_pc,mem_insn,mem_result,mem_storeval;
 reg [4:0] mem_rd; reg mem_we,mem_load,mem_store,mem_stop;
 reg [2:0] mem_kind,mem_fault;
 reg wb_v; reg [31:0] wb_pc,wb_insn,wb_result; reg [4:0] wb_rd; reg wb_we;
 wire [4:0] id_rs1=if_insn[19:15],id_rs2=if_insn[24:20],id_rd=if_insn[11:7];
 wire [31:0] id_imm;
 wire [3:0] id_op; wire [2:0] id_branch,id_mkind,id_fault;
 wire [1:0] id_jump;
 wire id_use1,id_use2,id_useimm,id_usepc,id_we,id_load,id_store,id_stop;
 rv32_decode dec(.insn(if_insn),.imm(id_imm),.alu_op(id_op),.branch_kind(id_branch),
  .jump_kind(id_jump),.use_rs1(id_use1),.use_rs2(id_use2),.use_imm(id_useimm),
  .use_pc(id_usepc),.reg_write(id_we),.load(id_load),.store(id_store),
  .mem_kind(id_mkind),.stop(id_stop),.fault(id_fault));

 // Bypass; youngest matching producer wins. A load cannot bypass from EX/MEM
 // before completion. ID/EX interlock waits one cycle (plus memory wait states).
 wire wb_match1=wb_v && wb_we && wb_rd!=0 && wb_rd==ex_rs1;
 wire wb_match2=wb_v && wb_we && wb_rd!=0 && wb_rd==ex_rs2;
 wire mem_match1=mem_v && mem_we && !mem_load && mem_rd!=0 && mem_rd==ex_rs1;
 wire mem_match2=mem_v && mem_we && !mem_load && mem_rd!=0 && mem_rd==ex_rs2;
 wire [31:0] a_fwd=(!ex_use1||ex_rs1==0)?32'd0:mem_match1?mem_result:wb_match1?wb_result:ex_rs1val;
 wire [31:0] b_fwd=(!ex_use2||ex_rs2==0)?32'd0:mem_match2?mem_result:wb_match2?wb_result:ex_rs2val;
 wire reg_commit=!rst && !halted && wb_v && wb_we && wb_rd!=0;
 wire [31:0] id_a=(reg_commit&&wb_rd==id_rs1)?wb_result:
                  reg_valid[id_rs1]?regs[id_rs1]:32'd0;
 wire [31:0] id_b=(reg_commit&&wb_rd==id_rs2)?wb_result:
                  reg_valid[id_rs2]?regs[id_rs2]:32'd0;
 wire [31:0] alu_y;
 rv32_alu alu(.a(ex_usepc?ex_pc:a_fwd),.b(ex_useimm?ex_imm:b_fwd),.op(ex_op),.y(alu_y));
 reg taken;
 always @* begin
  case(ex_branch)
   1:taken=(a_fwd==b_fwd); 2:taken=(a_fwd!=b_fwd);
   3:taken=($signed(a_fwd)<$signed(b_fwd)); 4:taken=($signed(a_fwd)>=$signed(b_fwd));
   5:taken=(a_fwd<b_fwd); 6:taken=(a_fwd>=b_fwd);
   default:taken=0;
  endcase
 end
 wire control_taken=(ex_jump!=0)||taken;
 wire [31:0] target=(ex_jump==2)?((a_fwd+ex_imm)&32'hfffffffe):(ex_pc+ex_imm);
 wire bad_target=control_taken && target[1:0]!=0;
 // Load/store addresses always use rs1 + imm. Only the low two bits
 // are needed for alignment, so the fault check bypasses the ALU mux.
 wire [1:0] data_offset=a_fwd[1:0]+ex_imm[1:0];
 wire bad_data=(ex_load||ex_store) &&
   ((ex_mkind[1:0]==1 && data_offset[0])||(ex_mkind[1:0]==2 && data_offset!=0));
 wire [2:0] exec_fault=ex_fault!=0?ex_fault:bad_target?3'd2:bad_data?3'd3:3'd0;
 wire exec_stop=ex_stop||exec_fault!=0;
 wire [31:0] exec_result=ex_jump!=0?ex_pc+4:alu_y;
 wire load_use=if_v && ex_v && ex_load && ex_rd!=0 &&
      ((id_use1 && id_rs1==ex_rd)||(id_use2 && id_rs2==ex_rd));
 assign imem_addr=pc;
 assign dmem_valid=mem_v && (mem_load||mem_store) && !mem_stop && !halted;
 assign dmem_write=mem_store;
 assign dmem_addr=mem_result;
 wire [4:0] lane_shift={mem_result[1:0],3'b000};
 assign dmem_wdata=mem_storeval<<lane_shift;
 assign dmem_wstrb=!mem_store?4'b0:mem_kind==0?(4'b0001<<mem_result[1:0]):
                   mem_kind==1?(4'b0011<<mem_result[1:0]):4'b1111;
 wire [31:0] shifted_read=dmem_rdata>>lane_shift;
 reg [31:0] loaded;
 always @* begin
  case(mem_kind)
   0:loaded={{24{shifted_read[7]}},shifted_read[7:0]};
   1:loaded={{16{shifted_read[15]}},shifted_read[15:0]};
   2:loaded=shifted_read;
   4:loaded={24'b0,shifted_read[7:0]};
   5:loaded={16'b0,shifted_read[15:0]};
   default:loaded=0;
  endcase
 end
 wire mem_wait=dmem_valid && !dmem_ready;
 wire bus_fault=dmem_valid && dmem_ready && dmem_error;
 // Reset only the validity bits so FPGA distributed RAM can hold the data.
 // x0 cannot commit a write, so its valid bit remains clear.
 always @(posedge clk) begin
  if(reg_commit) regs[wb_rd]<=wb_result;
  if(rst) reg_valid<=0;
  else if(reg_commit) reg_valid[wb_rd]<=1'b1;
 end
 // Retain forwarded values while a younger EX instruction is held behind a
 // waiting memory operation. Without this, a one-cycle WB bypass can vanish.
 always @(posedge clk) begin
  if(rst) begin
   pc<=RESET_PC; if_v<=0; ex_v<=0; mem_v<=0; wb_v<=0;
   if_pc<=0; if_insn<=0;
   ex_pc<=0; ex_insn<=0; ex_rs1val<=0; ex_rs2val<=0; ex_imm<=0;
   ex_rs1<=0; ex_rs2<=0; ex_rd<=0; ex_op<=0; ex_branch<=0; ex_mkind<=0; ex_fault<=0;
   ex_jump<=0; ex_use1<=0; ex_use2<=0; ex_useimm<=0; ex_usepc<=0;
   ex_we<=0; ex_load<=0; ex_store<=0; ex_stop<=0;
   mem_pc<=0; mem_insn<=0; mem_result<=0; mem_storeval<=0; mem_rd<=0;
   mem_we<=0; mem_load<=0; mem_store<=0; mem_stop<=0; mem_kind<=0; mem_fault<=0;
   wb_pc<=0; wb_insn<=0; wb_result<=0; wb_rd<=0; wb_we<=0;
   halted<=0; fault_code<=0; fault_pc<=0;
   cycle_count<=0; retired_count<=0; load_stalls<=0; memory_stalls<=0; redirects<=0;
   retire_valid<=0; retire_we<=0; retire_pc<=0; retire_insn<=0; retire_data<=0; retire_rd<=0;
  end else begin
   retire_valid<=0;
   if(!halted) begin
    cycle_count<=cycle_count+1;
    // WB always retires at most once, even under a memory wait.
    if(wb_v) begin
     retired_count<=retired_count+1;
     retire_valid<=1; retire_pc<=wb_pc; retire_insn<=wb_insn;
     retire_we<=wb_we && wb_rd!=0; retire_rd<=wb_rd; retire_data<=wb_result;
    end
    wb_v<=0;
    if(mem_v && (mem_stop || bus_fault)) begin
     halted<=1; fault_pc<=mem_pc; fault_code<=bus_fault?3'd4:mem_fault;
     if_v<=0; ex_v<=0; mem_v<=0;
    end else if(mem_wait) begin
     memory_stalls<=memory_stalls+1;
     if(ex_v) begin ex_rs1val<=a_fwd; ex_rs2val<=b_fwd; end
    end else begin
     wb_v<=mem_v; wb_pc<=mem_pc; wb_insn<=mem_insn;
     wb_result<=mem_load?loaded:mem_result; wb_rd<=mem_rd; wb_we<=mem_we;
     mem_v<=ex_v; mem_pc<=ex_pc; mem_insn<=ex_insn; mem_result<=exec_result;
     mem_storeval<=b_fwd; mem_rd<=ex_rd; mem_we<=ex_we && !exec_stop;
     mem_load<=ex_load && !exec_stop; mem_store<=ex_store && !exec_stop;
     mem_stop<=exec_stop; mem_kind<=ex_mkind; mem_fault<=exec_fault;
     if(ex_v && exec_stop) begin
      if_v<=0; ex_v<=0;
     end else if(ex_v && control_taken) begin
      redirects<=redirects+1; pc<=target; if_v<=0; ex_v<=0;
     end else if(load_use) begin
      load_stalls<=load_stalls+1; ex_v<=0;
     end else begin
      ex_v<=if_v; ex_pc<=if_pc; ex_insn<=if_insn; ex_rs1val<=id_a; ex_rs2val<=id_b;
      ex_imm<=id_imm; ex_rs1<=id_rs1; ex_rs2<=id_rs2; ex_rd<=id_rd; ex_op<=id_op;
      ex_branch<=id_branch; ex_mkind<=id_mkind; ex_fault<=id_fault; ex_jump<=id_jump;
      ex_use1<=id_use1; ex_use2<=id_use2; ex_useimm<=id_useimm; ex_usepc<=id_usepc;
      ex_we<=id_we; ex_load<=id_load; ex_store<=id_store; ex_stop<=id_stop;
      if(SERIAL!=0 && (if_v||ex_v||mem_v||wb_v)) if_v<=0;
      else begin if_v<=1; if_pc<=pc; if_insn<=imem_rdata; pc<=pc+4; end
     end
    end
   end
  end
 end
endmodule
