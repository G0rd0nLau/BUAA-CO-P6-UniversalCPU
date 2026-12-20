`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: mips
// Description: 
//   IM base 0x00003000 (16KiB), DM base 0x00000000 (12KiB).
//   Synchronous reset.
//////////////////////////////////////////////////////////////////////////////////
// ------------------------- 5-stage pipeline naming -------------------------
// stage 1  instruction fetch  (F)
// stage 2  instruction decode (D)
// stage 3  execute            (E)
// stage 4  memory access      (M)
// stage 5  write back         (W)
// --------------------------------------------------------------------------

/*
准则
1. fix完必须检查是否全部正常替换为fix完
e.g. M_A3 -> M_fixed_A3，必须修改转发也为M_fixed_A3
*/

module mips(
    input wire clk,
    input wire reset,
	 input [31:0] i_inst_rdata,
	 input [31:0] m_data_rdata,
	 
	 output [31:0] i_inst_addr,
	 output [31:0] m_data_addr,
	 output [31:0] m_data_wdata,
	 output [3:0] m_data_byteen,
	 output [31:0] m_inst_addr,
	 output w_grf_we,
	 output [4:0] w_grf_addr,
	 output [31:0] w_grf_wdata,
	 output [31:0] w_inst_addr
    );

	 
// --------------------- wires of each pipeline stage ------------------------
	
// --------------------------- F zone ---------------------------
// ----- PC & NPC -----
wire	[31:0]	F_PC;
wire	[31:0]	F_NPC;
wire	[31:0]	F_PCplus8; // PC+8: the value written to $31 by jal / jalr

// ----- IM -----
wire	[31:0]	F_Instr;

// --------------------------- D zone ---------------------------

// pipeline registers: F -> D
wire	[31:0] 	D_PCplus8;
wire	[31:0] 	D_PC;

// D Controller
wire	D_RegDst;
wire 	[4:0] D_NPC_sel;
wire 	D_EXTop;
wire	D_RegRa;
wire	[6:0]	D_type;
wire	[3:0] D_t_rs;
wire	[3:0] D_t_rt;
wire	[3:0] D_t;

// D Instruction
// every stage decodes the instruction again so that the forwarding and
// stall logic can look at rs / rt / rd of the instruction in that stage
wire	[31:0] 	D_Instr;
wire	[5:0] 	D_OpCode;
wire	[4:0]		D_rs;

wire	[4:0]		D_rt;
wire	[4:0]		D_rd;
wire	[4:0]	 	D_shamt;
wire	[5:0]		D_Funct;
wire	[15:0]	D_imm16;
wire 	[25:0] 	D_imm26;

// GRF(R)
wire	[4:0] 	D_A1;
wire	[4:0]		D_A2;
wire	[4:0]		D_A3;
wire	[31:0]	D_RD1;
wire	[31:0]	D_RD2;

// EXT
wire	[31:0]	D_ext32;

// CMP
wire 	D_zero;

// --------------------------- E zone ---------------------------

// pipeline registers: D -> E
wire 	[31:0] 	E_PCplus8;
wire 	[31:0] 	E_PC;
wire 	[31:0] 	E_RD1;
wire 	[31:0] 	E_RD2;
wire 	[4:0] 	E_A3;
wire 	[31:0] 	E_ext32;

// E Controller
wire	[1:0]    E_ALUsrc;
wire	[6:0] 	E_type;
wire	[3:0] 	E_t_rs;
wire	[3:0] 	E_t_rt;
wire	[3:0] 	E_t;

// E Instruction
wire 	[31:0]	E_Instr;
wire 	[5:0] 	E_OpCode;
wire	[4:0] 	E_rs;
wire 	[4:0] 	E_rt;
wire 	[4:0] 	E_rd;
wire 	[4:0] 	E_shamt;
wire 	[5:0] 	E_Funct;
wire 	[15:0] 	E_imm16;
wire 	[25:0] 	E_imm26;

// ALU
wire 	[31:0] 	E_inputA;
wire 	[31:0] 	E_inputB;
wire 	[31:0] 	E_outputA;

// MDU
wire E_start;
wire E_mffix;
wire E_busy;
wire [31:0] E_outputB;
wire [31:0] E_fixed_outputA;

// --------------------------- M zone ---------------------------

// pipeline registers: E -> M
wire 	[31:0] 	M_PCplus8;
wire 	[31:0] 	M_PC;
wire 	[31:0] 	M_outputA;
wire  [31:0] 	M_RD1;
wire 	[31:0] 	M_RD2;
wire 	[4:0] 	M_A3;
wire  [31:0]   M_RegWriteData;

// M Controller
wire 	[3:0]  	M_MemByteWrite;
wire 	[6:0] 	M_type;
wire 	[3:0] 	M_t_rs;
wire 	[3:0] 	M_t_rt;
wire 	[3:0] 	M_t;

// M Instruction
wire 	[31:0] 	M_Instr;
wire 	[5:0] 	M_OpCode;
wire 	[4:0] 	M_rs;
wire 	[4:0] 	M_rt;
wire 	[4:0] 	M_rd;
wire 	[4:0] 	M_shamt;
wire 	[5:0] 	M_Funct;
wire 	[15:0] 	M_imm16;
wire 	[25:0] 	M_imm26;

// DM
wire  [31:0]   M_fixedWD_Mem;
wire 	[31:0] 	M_addr;
wire 	[31:0] 	M_WD_Mem;
wire 	[31:0] 	M_data;
wire	[31:0]	M_DE_data;
wire	[4:0] 	M_fixed_A3;
wire	[31:0] 	M_fixed_data;

wire	[31:0]	M_fwd_val;

// 内存外置	 
assign m_data_addr = M_addr;
assign m_data_wdata = M_fixedWD_Mem;
assign m_data_byteen = M_MemByteWrite;
assign M_data = m_data_rdata;	 

// --------------------------- W zone ---------------------------
// pipeline registers: M -> W
wire 	[31:0] 	W_PCplus8;
wire 	[31:0] 	W_PC;
wire 	[31:0] 	W_outputA;
wire 	[31:0] 	W_data;
wire  [31:0]   W_RegWriteData;

// W Controller
wire 	W_MemtoReg;
wire 	W_RegWrite;
wire 	W_PCtoReg;
wire 	[6:0] W_type;
wire 	[3:0] W_t_rs;
wire 	[3:0] W_t_rt;
wire 	[3:0] W_t;

// W Instruction
wire 	[31:0] 	W_Instr;
wire 	[5:0] 	W_OpCode;
wire 	[4:0] 	W_rs;
wire 	[4:0] 	W_rt;
wire 	[4:0] 	W_rd;
wire 	[4:0] 	W_shamt;
wire 	[5:0] 	W_Funct;
wire 	[15:0] 	W_imm16;
wire 	[25:0] 	W_imm26;

// GRF(W)
wire 	[4:0] 	W_A3;
wire 	[31:0] 	W_WD_Reg;

// ------------------------ forwarding and stall signals ---------------------
// ------------------------------ forwarding --------------------------------
// corrected (forwarded) operand values
wire 	[31:0] 	D_fixedRD1;
wire 	[31:0] 	D_fixedRD2;
wire 	[31:0] 	E_fixedRD1;
wire 	[31:0] 	E_fixedRD2;
wire 	[31:0] 	M_fixedRD2;

// tuse and tnew
wire 	[3:0] D_t_rsuse;
wire 	[3:0] D_t_rtuse;
wire 	[3:0] D_t_new;

wire 	[3:0] E_t_rsuse;
wire 	[3:0] E_t_rtuse;
wire 	[3:0] E_t_new;

wire 	[3:0] M_t_rsuse;
wire 	[3:0] M_t_rtuse;
wire 	[3:0] M_t_new;

wire 	[3:0] W_t_rsuse;
wire 	[3:0] W_t_rtuse;
wire 	[3:0] W_t_new;

// isPCplus8
// is the forwarding source the link value PC+8 ?
wire 	E_isPCplus8;
wire 	M_isPCplus8;

// forward
// forwarding data paths (15 in total)
wire 	D_RD1_from_E_PCplus8;
wire 	D_RD2_from_E_PCplus8;
    
wire D_RD1_from_M_PCplus8;
wire D_RD2_from_M_PCplus8;
wire E_RD1_from_M_PCplus8;
wire E_RD2_from_M_PCplus8;
    
wire D_RD1_from_M;
wire D_RD2_from_M;
wire E_RD1_from_M;
wire E_RD2_from_M;
   
wire D_RD1_from_W;
wire D_RD2_from_W;
wire E_RD1_from_W;
wire E_RD2_from_W;
wire M_RD2_from_W;

// stall /////////////////////////////////
// pipeline register enables / clears
wire PC_en;
wire FD_en;
wire DE_en;
wire EM_en;
wire MW_en;

wire FD_clear;
wire DE_clear;
wire EM_clear;
wire MW_clear;

// stall
// stall detected in the D stage
wire D_stall;
wire D_ismult;

// ------------------------------- modules ----------------------------------

// --------------------------- F zone ---------------------------
PC PC (
	.clk(clk),
	.reset(reset),
	.PC_en(PC_en),
	.NPC(F_NPC),
	.PC(F_PC)
);

NPC NPC (
	.F_PC(F_PC),
	.NPC_sel(D_NPC_sel),
	.zero(D_zero),
	.imm16(D_imm16),
	.imm26(D_imm26),
	.inputA(D_fixedRD1),
	.inputB(D_fixedRD2),
	.npc(F_NPC)
);

FDreg FDreg (
	.clk(clk),
	.reset(reset),
	.FD_en(FD_en),
	.FD_clear(FD_clear),
	.F_Instr(F_Instr),
	.F_PCplus8(F_PCplus8),
	.F_PC(F_PC),
	.D_Instr(D_Instr),
	.D_PCplus8(D_PCplus8),
	.D_PC(D_PC)
);

// --------------------------- D zone ---------------------------

Controller DController (
	.OpCode(D_OpCode),
	.Funct(D_Funct),
	.RegDst(D_RegDst),
	.NPC_sel(D_NPC_sel),
	.EXTop(D_EXTop),
	.RegRa(D_RegRa),
	.Type(D_type), 
	.t_rs(D_t_rs), 
	.t_rt(D_t_rt), 
	.t(D_t)
);

GRF GRF (
	.clk(clk), 
	.reset(reset), 
	.WE(W_RegWrite),
	.WPC(W_PC),
	.A1(D_A1), 
	.A2(D_A2),
   .A3(W_A3), 
	.WD(W_WD_Reg), 
	.RD1(D_RD1), 
	.RD2(D_RD2)
);
EXT EXT (
	.imm16(D_imm16), 
	.EXTop(D_EXTop), 
	.ext32(D_ext32)
);
    // note: the CMP inputs are the corrected values D_fixedRD1 / D_fixedRD2
CMP CMP (
	.inputA(D_fixedRD1), 
	.inputB(D_fixedRD2),
	//.imm16(D_imm16),
	.type(D_type), 
	.zero(D_zero)
);
    // note: the DE register latches D_fixedRD1 / D_fixedRD2, not the raw read data
	 
integer i;
reg [5:0] bel_count;
reg [5:0] bel_idx;

always @(*) begin
	bel_count = 6'd0;
	bel_idx = 6'd0;
	for (i = 0; i < 4; i = i + 1) begin
		if (D_fixedRD1[8*i +: 8] == D_fixedRD2[8*i +: 8]) begin
			bel_count = bel_count + 1;
			bel_idx = i;
		end
	end
end

wire [4:0] D_fixed_A3 = /*(D_type == 6'bXXXXXX && ~D_zero) ? 5'b00000 : // 取消写入
								(D_type == 6'b110011) ? D_rs : // 写入GRF[rs] */
								(D_type == 7'b1000000 && ~D_zero) ? 5'b00000 :
								(D_type == 7'b1001011 && ~D_zero) ? 5'b00000 :
								(D_type == 7'b1001110) ? 5'd29 :
								(D_type == 7'b1011001 && D_zero) ? D_fixedRD1[8*bel_idx +: 5] :
								(D_type == 7'b1011001 && ~D_zero) ? 5'b00000 :
								D_A3;
// D级修正后的写寄存器编号

DEreg DEreg (
	.clk(clk), 
	.reset(reset), 
	.DE_en(DE_en), 
	.DE_clear(DE_clear),
	.D_Instr(D_Instr), 
	.D_PCplus8(D_PCplus8), 
	.D_PC(D_PC),
	.D_RD1(D_fixedRD1), 
	.D_RD2(D_fixedRD2), 
	.D_A3(D_fixed_A3), 
	.D_ext32(D_ext32),
	.E_Instr(E_Instr), 
	.E_PCplus8(E_PCplus8), 
	.E_PC(E_PC),
	.E_RD1(E_RD1), 
	.E_RD2(E_RD2), 
	.E_A3(E_A3), 
	.E_ext32(E_ext32)
);

// --------------------------- E zone ---------------------------
Controller EController (
	.OpCode(E_OpCode), 
	.Funct(E_Funct), 
	.ALUsrc(E_ALUsrc),
	.Type(E_type), 
	.mffix(E_mffix),
	.start(E_start),
	.t_rs(E_t_rs), 
	.t_rt(E_t_rt), 
	.t(E_t)
);

MDU MDU (
	.clk(clk),
	.reset(reset),
	.start(E_start),
	.inputA(E_inputA),
	.inputB(E_inputB),
	.type(E_type),
	.busy(E_busy),
	.outputB(E_outputB)
);

ALU ALU (
	.inputA(E_inputA),
	.inputB(E_inputB),
	.shamt(E_shamt),
	.imm16(E_imm16),
	.type(E_type),
	.outputA(E_outputA)
);
    // note: the EM register latches the corrected value E_fixedRD2
EMreg EMreg (
	.clk(clk), 
	.reset(reset), 
	.EM_en(EM_en), 
	.EM_clear(EM_clear),
	.E_Instr(E_Instr), 
	.E_PCplus8(E_PCplus8), 
	.E_PC(E_PC),
	.E_outputA(E_fixed_outputA), 
	.E_RD2(E_fixedRD2), 
	.E_A3(E_A3),
	.M_Instr(M_Instr), 
	.M_PCplus8(M_PCplus8), 
	.M_PC(M_PC),
	.M_outputA(M_outputA), 
	.M_RD2(M_RD2), 
	.M_A3(M_A3)
);


// --------------------------- M zone ---------------------------
Controller MController (
	.OpCode(M_OpCode), 
	.Funct(M_Funct),
	.Type(M_type), 
	.t_rs(M_t_rs), 
	.t_rt(M_t_rt), 
	.t(M_t)
);

BE BE (
	.addr(M_addr),
	.data(M_WD_Mem),
	.type(M_type),
	.MemByteWrite(M_MemByteWrite),
	.fixed_data(M_fixedWD_Mem)
);

DE DE (
	.addr(M_addr),
	.data(M_data),
	.type(M_type),
	.fixed_data(M_DE_data)
);

/*
wire M_is_DEFINE;
wire M_DEFINE_judge;

assign ...
assign ...
*/

wire M_is_lb = (M_type == 7'b0011100);
wire M_is_lh = (M_type == 7'b0011011);
wire M_is_lw = (M_type == 7'b0000101);

wire M_is_lwld = (M_type == 7'b1000010);
wire M_lwld_judge = (M_DE_data >= 32'h00003000 && M_DE_data[1:0] == 2'b00);

wire M_is_lhsb = (M_type == 7'b1000101);
wire M_lhsb_judge = (~M_outputA[0]);

wire M_is_lhsh = (M_type == 7'b1000111);
wire M_lhsh_judge = (~M_outputA[0]);

wire M_is_lhonez = (M_type == 7'b1001001);
wire [15:0] M_lhonez_half = M_addr[1] ? m_data_rdata[31:16] : m_data_rdata[15:0];
wire [4:0] M_lhonez_count =
    {4'd0, M_DE_data[0]}  + {4'd0, M_DE_data[1]}  + {4'd0, M_DE_data[2]}  + {4'd0, M_DE_data[3]}  +
    {4'd0, M_DE_data[4]}  + {4'd0, M_DE_data[5]}  + {4'd0, M_DE_data[6]}  + {4'd0, M_DE_data[7]}  +
    {4'd0, M_DE_data[8]}  + {4'd0, M_DE_data[9]}  + {4'd0, M_DE_data[10]} + {4'd0, M_DE_data[11]} +
    {4'd0, M_DE_data[12]} + {4'd0, M_DE_data[13]} + {4'd0, M_DE_data[14]} + {4'd0, M_DE_data[15]};
wire M_lhonez_judge = (M_lhonez_count > 5'd8);

wire M_is_lwm = (M_type == 7'b1001101);
wire [31:0] M_lwm_diff = M_DE_data - M_RD2;

wire M_is_jap = (M_type == 7'b1001110);
wire [31:0] M_jap_data = M_outputA - 32'd4;

wire M_is_lwmx = (M_type == 7'b1010000);
wire M_lwmx_judge = ($signed(M_DE_data) > $signed(M_RD2));

wire M_is_lwer = (M_type == 7'b1010010);
wire [31:0] M_lwer_dest = (M_DE_data + M_RD2) & 32'h0000001e;

wire M_is_lpx = (M_type == 7'b1010110);
wire [4:0] M_lpx_number = M_DE_data[4:0];
wire [4:0] M_lpx_dest = M_lpx_number >= 31 ? 5'd31 :
								(M_lpx_number >= 29 && M_lpx_number < 31) ? 5'd29 :
								(M_lpx_number >= 23 && M_lpx_number < 29) ? 5'd23 :
								(M_lpx_number >= 19 && M_lpx_number < 23) ? 5'd19 :
								(M_lpx_number >= 17 && M_lpx_number < 19) ? 5'd17 :
								(M_lpx_number >= 13 && M_lpx_number < 17) ? 5'd13 :
								(M_lpx_number >= 11 && M_lpx_number < 13) ? 5'd11 :
								(M_lpx_number >= 7 && M_lpx_number < 11) ? 5'd7 :
								(M_lpx_number >= 5 && M_lpx_number < 7) ? 5'd5 :
								(M_lpx_number >= 3 && M_lpx_number < 5) ? 5'd3 :
								(M_lpx_number >= 2 && M_lpx_number < 3) ? 5'd2 :
								5'd0;
								
wire M_is_lnb = (M_type == 7'b1011010);
wire [7:0] M_lnb_ref = M_fixedRD2[7:0];
reg [8:0] M_lnb_best;
reg [2:0] M_lnb_idx;
reg [7:0] M_lnb_x;
reg [7:0] M_lnb_dist;

always @(*) begin
    M_lnb_best = 9'd256;
    M_lnb_idx  = 3'd0;
    for (i = 0; i < 4; i = i + 1) begin
        M_lnb_x    = M_DE_data[8*i +: 8];
        M_lnb_dist = (M_lnb_x >= M_lnb_ref) ? (M_lnb_x - M_lnb_ref) : (M_lnb_ref - M_lnb_x);
        if ({1'b0, M_lnb_dist} < M_lnb_best) begin
            M_lnb_best = {1'b0, M_lnb_dist};
            M_lnb_idx  = i[2:0];
        end
    end
end

// =-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-=-

assign M_fixed_A3 = 	//(M_is_DEFINE && M_DEFINE_judge) ? 5'd0 :
							//(M_is_DEFINE && M_DEFINE_judge) ? 5'b11111 :
							(M_is_lwld && M_lwld_judge) ? 5'b11111 :
							(M_is_lhsb && ~M_lhsb_judge) ? 5'd0 :
							(M_is_lhsh && ~M_lhsh_judge) ? 5'd0 :
							(M_is_lhonez && ~M_lhonez_judge) ? 5'b11111 :
							(M_is_lwm) ? M_lwm_diff[4:0] :
							(M_is_lwmx && M_lwmx_judge) ? 5'd5 :
							(M_is_lwmx && ~M_lwmx_judge) ? 5'd4 :
							(M_is_lwer) ? M_lwer_dest[4:0] :
							(M_is_lpx) ? M_lpx_dest :
							(M_is_lnb) ? (M_rt + M_lnb_idx) :
							M_A3;
// M阶段修正后的写寄存器编号
							
assign M_fixed_data = 	//(M_is_DEFINE && M_DEFINE_judge) ? M_DEFINE_data :
								(M_is_lhonez && ~M_lhonez_judge) ? M_PC + 32'd4 :
								M_DE_data;
// M阶段修正后的M_data数据，接管MemtoReg=1'b1情况
							
assign M_RegWriteData = //(M_is_DEFINE && M_DEFINE_judge) ? M_DEFINE_data :
								(M_is_jap) ? M_jap_data :
								(M_is_lnb) ? {24'd0, M_DE_data[8*M_lnb_idx +: 8]} :
								M_outputA;
// M阶段修正后的写入寄存器值，接管非MemtoReg且非RegRa且整位修改情况
								
assign M_fwd_val = 	(M_is_lb || M_is_lh || M_is_lw/* || M_is_DEFINE*/) ? M_fixed_data :
							(M_is_lwld || M_is_lhsb || M_is_lhsh || M_is_lhonez || M_is_lwmx || M_is_lwer || M_is_lpx) ? M_fixed_data :
							(M_is_jap || M_is_lnb) ? M_RegWriteData :
							//(M_is_DEFINE) ? M_RegWriteData :
							M_RegWriteData;
// M级向前转发的值


// ----------------------------------------------------------

MWreg MWreg (
	.clk(clk), 
	.reset(reset), 
	.MW_en(MW_en), 
	.MW_clear(MW_clear),
	.M_Instr(M_Instr), 
	.M_PCplus8(M_PCplus8), 
	.M_PC(M_PC),
	.M_A3(M_fixed_A3), 
	.M_outputA(M_outputA), 
	.M_data(M_fixed_data),
	.M_RegWriteData(M_RegWriteData),
	.W_Instr(W_Instr), 
	.W_PCplus8(W_PCplus8), 
	.W_PC(W_PC),
	.W_A3(W_A3), 
	.W_outputA(W_outputA), 
	.W_data(W_data),
	.W_RegWriteData(W_RegWriteData)
);
    
// --------------------------- W zone ---------------------------
Controller WController (
	.OpCode(W_OpCode), 
	.Funct(W_Funct), 
	.MemtoReg(W_MemtoReg),
	.RegWrite(W_RegWrite), 
	.PCtoReg(W_PCtoReg), 
	.Type(W_type), 
	.t_rs(W_t_rs), 
	.t_rt(W_t_rt), 
	.t(W_t)
);

// --------------------------- wire assignments ----------------------------
// F zone ////////////////////////////////
    assign F_PCplus8 = F_PC + 32'h00000008;
    
    // D zone ////////////////////////////////
	 wire D_is_jap = (D_type == 7'b1001110);
	 
    assign D_OpCode = D_Instr[31:26];
    assign D_rs = D_is_jap ? 5'd29 : D_Instr[25:21];
    assign D_rt = D_Instr[20:16];
    assign D_rd = D_Instr[15:11];
    assign D_shamt = D_Instr[10:6];
    assign D_Funct = D_Instr[5:0];
    assign D_imm16 = D_Instr[15:0];
    assign D_imm26 = D_Instr[25:0];
    
    assign D_A1 = D_rs;
    assign D_A2 = D_rt;
    assign D_A3 = (D_RegRa) ? 5'b11111 :
                  (D_RegDst) ? D_rd : D_rt;

    // E zone ////////////////////////////////
    assign E_OpCode = E_Instr[31:26];
    assign E_rs = E_Instr[25:21];
    assign E_rt = E_Instr[20:16];
    assign E_rd = E_Instr[15:11];
    assign E_shamt = E_Instr[10:6];
    assign E_Funct = E_Instr[5:0];
    assign E_imm16 = E_Instr[15:0];
    assign E_imm26 = E_Instr[25:0];
    
    // note: the ALU operands are the corrected values E_fixedRD1 / E_fixedRD2
    assign E_inputA = E_fixedRD1;
    assign E_inputB = (E_ALUsrc == 2'b01) ? E_ext32 : E_fixedRD2;
    
    // M zone ////////////////////////////////
    assign M_OpCode = M_Instr[31:26];
    assign M_rs = M_Instr[25:21];
    assign M_rt = M_Instr[20:16];
    assign M_rd = M_Instr[15:11];
    assign M_shamt = M_Instr[10:6];
    assign M_Funct = M_Instr[5:0];
    assign M_imm16 = M_Instr[15:0];
    assign M_imm26 = M_Instr[25:0];

    assign M_addr = M_outputA;
    // the store data is the corrected value M_fixedRD2 (forwarding from W)
    assign M_WD_Mem = M_is_jap ? M_PCplus8 : M_fixedRD2;
    
	
	 
    // W zone ////////////////////////////////
    assign W_OpCode = W_Instr[31:26];
    assign W_rs = W_Instr[25:21];
    assign W_rt = W_Instr[20:16];
    assign W_rd = W_Instr[15:11];
    assign W_shamt = W_Instr[10:6];
    assign W_Funct = W_Instr[5:0];
    assign W_imm16 = W_Instr[15:0];
    assign W_imm26 = W_Instr[25:0];
    
    assign W_WD_Reg = (W_PCtoReg) ? W_PCplus8 :
                      (W_MemtoReg) ? W_data : W_RegWriteData;
    
	 assign i_inst_addr = F_PC;
	 assign F_Instr = i_inst_rdata;

	assign E_fixed_outputA = 	(E_mffix) ? E_outputB :
										E_outputA;
	 
	assign m_inst_addr = M_PC;
	// M级PC外显

	 assign w_grf_we = W_RegWrite;
	 assign w_grf_addr = W_A3;
	 assign w_grf_wdata = W_WD_Reg;
	 assign w_inst_addr = W_PC;
	 
	 
// --------------------------- forwarding and stall ------------------------

// forward ///////////////////////////////
    // fixed data
    // priority when several sources match: E > M > W
	 // 转发，将上一层指令刚修改过的结果转发给下一层，并判断信号来源MUX
    assign D_fixedRD1 = (D_RD1_from_E_PCplus8) ? E_PCplus8 :
                        (D_RD1_from_M_PCplus8) ? M_PCplus8 :
                        (D_RD1_from_M) ? M_fwd_val :
                        (D_RD1_from_W) ? W_WD_Reg : D_RD1;
    assign D_fixedRD2 = (D_RD2_from_E_PCplus8) ? E_PCplus8 :
                        (D_RD2_from_M_PCplus8) ? M_PCplus8 :
                        (D_RD2_from_M) ? M_fwd_val :
                        (D_RD2_from_W) ? W_WD_Reg : D_RD2;
    assign E_fixedRD1 = (E_RD1_from_M_PCplus8) ? M_PCplus8 :
                        (E_RD1_from_M) ? M_fwd_val :
                        (E_RD1_from_W) ? W_WD_Reg : E_RD1;
    assign E_fixedRD2 = (E_RD2_from_M_PCplus8) ? M_PCplus8 :
                        (E_RD2_from_M) ? M_fwd_val :
                        (E_RD2_from_W) ? W_WD_Reg : E_RD2;
    assign M_fixedRD2 = (M_RD2_from_W) ? W_WD_Reg : 
								M_RD2;

    // tuse and tnew
    assign D_t_rsuse = D_t_rs;
    assign D_t_rtuse = D_t_rt;
    assign D_t_new = D_t;

    assign E_t_rsuse = (E_t_rs == 4'hf) ? 4'hf :
                       (E_t_rs >= 4'h1) ? (E_t_rs - 4'h1) : 4'h0;
    assign E_t_rtuse = (E_t_rt == 4'hf) ? 4'hf :
                       (E_t_rt >= 4'h1) ? (E_t_rt - 4'h1) : 4'h0;
    assign E_t_new = (E_t == 4'hf) ? 4'hf :
                     (E_t >= 4'h1) ? (E_t - 4'h1) : 4'h0;

    assign M_t_rsuse = (M_t_rs == 4'hf) ? 4'hf :
                       (M_t_rs >= 4'h2) ? (M_t_rs - 4'h2) : 4'h0;
    assign M_t_rtuse = (M_t_rt == 4'hf) ? 4'hf :
                       (M_t_rt >= 4'h2) ? (M_t_rt - 4'h2) : 4'h0;
    assign M_t_new = (M_t == 4'hf) ? 4'hf :
                     (M_t >= 4'h2) ? (M_t - 4'h2) : 4'h0;

    assign W_t_rsuse = (W_t_rs == 4'hf) ? 4'hf :
                       (W_t_rs >= 4'h3) ? (W_t_rs - 4'h3) : 4'h0;
    assign W_t_rtuse = (W_t_rt == 4'hf) ? 4'hf :
                       (W_t_rt >= 4'h3) ? (W_t_rt - 4'h3) : 4'h0;
    assign W_t_new = (W_t == 4'hf) ? 4'hf :
                     (W_t >= 4'h3) ? (W_t - 4'h3) : 4'h0;

    // isPCplus8: the link value of jal (type 6'b001010) and jalr (6'b001100)
    // is ready at the end of the E stage, so it is forwarded from E as well
    assign E_isPCplus8 = (E_type == 7'b0001010) || (E_type == 7'b0001100) || (E_type == 7'b1000000) || (E_type == 7'b1000011) || (E_type == 7'b1001011) || (E_type == 7'b1011001); //|| (E_type == 6'bXXXXXX)
    assign M_isPCplus8 = (M_type == 7'b0001010) || (M_type == 7'b0001100) || (M_type == 7'b1000000) || (M_type == 7'b1000011) || (M_type == 7'b1001011) || (M_type == 7'b1011001); //|| (E_type == 6'bXXXXXX)
	 // 写入值是PC+8
	 
    // forward
    // a forward happens when:
    //   1. the source is really PC+8 (jal / jalr) when needed
    //   2. the destination register is not $0
    //   3. producer and consumer name the same register
    //   4. the consumer really reads that operand (t_use != 4'hf)
    //   5. the producer really writes a result (t_new != 4'hf)
    //   6. the result is ready before the consumer needs it (t_use >= t_new)
    assign D_RD1_from_E_PCplus8 = (E_isPCplus8 && E_A3 != 5'b00000 && D_rs == E_A3 && D_t_rsuse != 4'hf && E_t_new != 4'hf && D_t_rsuse >= E_t_new) ? 1'b1 : 1'b0;
    assign D_RD2_from_E_PCplus8 = (E_isPCplus8 && E_A3 != 5'b00000 && D_rt == E_A3 && D_t_rtuse != 4'hf && E_t_new != 4'hf && D_t_rtuse >= E_t_new) ? 1'b1 : 1'b0;
    
    assign D_RD1_from_M_PCplus8 = (M_isPCplus8 && M_fixed_A3 != 5'b00000 && D_rs == M_fixed_A3 && D_t_rsuse != 4'hf && M_t_new != 4'hf && D_t_rsuse >= M_t_new) ? 1'b1 : 1'b0;
    assign D_RD2_from_M_PCplus8 = (M_isPCplus8 && M_fixed_A3 != 5'b00000 && D_rt == M_fixed_A3 && D_t_rtuse != 4'hf && M_t_new != 4'hf && D_t_rtuse >= M_t_new) ? 1'b1 : 1'b0;
    assign E_RD1_from_M_PCplus8 = (M_isPCplus8 && M_fixed_A3 != 5'b00000 && E_rs == M_fixed_A3 && E_t_rsuse != 4'hf && M_t_new != 4'hf && E_t_rsuse >= M_t_new) ? 1'b1 : 1'b0;
    assign E_RD2_from_M_PCplus8 = (M_isPCplus8 && M_fixed_A3 != 5'b00000 && E_rt == M_fixed_A3 && E_t_rtuse != 4'hf && M_t_new != 4'hf && E_t_rsuse >= M_t_new) ? 1'b1 : 1'b0;
    
    assign D_RD1_from_M = (~M_isPCplus8 && M_fixed_A3 != 5'b00000 && D_rs == M_fixed_A3 && D_t_rsuse != 4'hf && M_t_new != 4'hf && D_t_rsuse >= M_t_new) ? 1'b1 : 1'b0;
    assign D_RD2_from_M = (~M_isPCplus8 && M_fixed_A3 != 5'b00000 && D_rt == M_fixed_A3 && D_t_rtuse != 4'hf && M_t_new != 4'hf && D_t_rtuse >= M_t_new) ? 1'b1 : 1'b0;
    assign E_RD1_from_M = (~M_isPCplus8 && M_fixed_A3 != 5'b00000 && E_rs == M_fixed_A3 && E_t_rsuse != 4'hf && M_t_new != 4'hf && E_t_rsuse >= M_t_new) ? 1'b1 : 1'b0;
    assign E_RD2_from_M = (~M_isPCplus8 && M_fixed_A3 != 5'b00000 && E_rt == M_fixed_A3 && E_t_rtuse != 4'hf && M_t_new != 4'hf && E_t_rsuse >= M_t_new) ? 1'b1 : 1'b0;
    
    assign D_RD1_from_W = (W_RegWrite && W_A3 != 5'b00000 && D_rs == W_A3 && D_t_rsuse != 4'hf && W_t_new != 4'hf && D_t_rsuse >= W_t_new) ? 1'b1 : 1'b0;
    assign D_RD2_from_W = (W_RegWrite && W_A3 != 5'b00000 && D_rt == W_A3 && D_t_rtuse != 4'hf && W_t_new != 4'hf && D_t_rtuse >= W_t_new) ? 1'b1 : 1'b0;
    assign E_RD1_from_W = (W_RegWrite && W_A3 != 5'b00000 && E_rs == W_A3 && E_t_rsuse != 4'hf && W_t_new != 4'hf && E_t_rsuse >= W_t_new) ? 1'b1 : 1'b0;
    assign E_RD2_from_W = (W_RegWrite && W_A3 != 5'b00000 && E_rt == W_A3 && E_t_rtuse != 4'hf && W_t_new != 4'hf && E_t_rtuse >= W_t_new) ? 1'b1 : 1'b0;
    assign M_RD2_from_W = (W_RegWrite && W_A3 != 5'b00000 && M_rt == W_A3 && M_t_rtuse != 4'hf && W_t_new != 4'hf && M_t_rtuse >= W_t_new) ? 1'b1 : 1'b0;

    // stall /////////////////////////////////
    // pipeline reg
    assign PC_en = (D_stall) ? 1'b0 : 1'b1;
    assign FD_en = (D_stall) ? 1'b0 : 1'b1;
    assign DE_en = 1'b1;
    assign EM_en = 1'b1;
    assign MW_en = 1'b1;

    assign FD_clear = //((D_type == 6'bxxxxxx) && (D_zero == 1'b0) && (D_stall == 1'b0)) ? 1'b1 : // BGEZALL
							 ((D_type == 7'b1011001) && (D_zero == 1'b0) && (D_stall == 1'b0)) ? 1'b1 : // BEL
							 1'b0; // 清空延迟槽
							 
    assign DE_clear = (D_stall) ? 1'b1 : 1'b0;
    assign EM_clear = 1'b0;
    assign MW_clear = 1'b0;

    // stall (insert one bubble) when:
    //   1. the destination register is not $0
    //   2. producer and consumer name the same register
    //   3. the consumer really reads that operand (t_use != 4'hf)
    //   4. the producer really writes a result (t_new != 4'hf)
    //   5. the result is NOT ready in time (t_use < t_new)
	 
    assign D_stall = //((E_type == 6'bXXXXXX) && (D_t_rsuse != 4'hf || D_t_rtuse != 4'hf)) ? 1'b1 : // 目的寄存器编号要到M级后才算出来，如果紧跟lrm后读取word[4:0]，无法匹配就会漏掉阻塞。
							((E_type == 7'b1000010) && (D_t_rsuse != 4'hf || D_t_rtuse != 4'hf)) ? 1'b1 : // lwld
							((E_type == 7'b1001001) && (D_t_rsuse != 4'hf || D_t_rtuse != 4'hf)) ? 1'b1 : // lhonez
							((E_type == 7'b1001101) && (D_t_rsuse != 4'hf || D_t_rtuse != 4'hf)) ? 1'b1 : // lwm
							((E_type == 7'b1010000) && (D_t_rsuse != 4'hf || D_t_rtuse != 4'hf)) ? 1'b1 : // lwmx
							((E_type == 7'b1010010) && (D_t_rsuse != 4'hf || D_t_rtuse != 4'hf)) ? 1'b1 : // lwer
							((E_type == 7'b1010110) && (D_t_rsuse != 4'hf || D_t_rtuse != 4'hf)) ? 1'b1 : // lpx
							((E_type == 7'b1011010) && (D_t_rsuse != 4'hf || D_t_rtuse != 4'hf)) ? 1'b1 : // lnb
							(E_A3 != 5'b00000 && D_rs == E_A3 && D_t_rsuse != 4'hf && E_t_new != 4'hf && D_t_rsuse < E_t_new) ? 1'b1 :
                     (E_A3 != 5'b00000 && D_rt == E_A3 && D_t_rtuse != 4'hf && E_t_new != 4'hf && D_t_rtuse < E_t_new) ? 1'b1 :
                     (M_fixed_A3 != 5'b00000 && D_rs == M_fixed_A3 && D_t_rsuse != 4'hf && M_t_new != 4'hf && D_t_rsuse < M_t_new) ? 1'b1 :
                     (M_fixed_A3 != 5'b00000 && D_rt == M_fixed_A3 && D_t_rtuse != 4'hf && M_t_new != 4'hf && D_t_rtuse < M_t_new) ? 1'b1 :
                     (W_A3 != 5'b00000 && D_rs == W_A3 && D_t_rsuse != 4'hf && W_t_new != 4'hf && D_t_rsuse < W_t_new) ? 1'b1 :
                     (W_A3 != 5'b00000 && D_rt == W_A3 && D_t_rtuse != 4'hf && W_t_new != 4'hf && D_t_rtuse < W_t_new) ? 1'b1 : 
							(D_ismult & (E_start | E_busy)) ? 1'b1 :
							1'b0;
							
	 assign D_ismult = (D_type == 7'b0110000 || D_type == 7'b0110001 || D_type == 7'b0110010 || D_type == 7'b0110011 ||
							  D_type == 7'b0110100 || D_type == 7'b0110101 || D_type == 7'b0110110 || D_type == 7'b0110111 ||
							  // DEFINE
							  D_type == 7'b1000001 || D_type == 7'b1000100 || D_type == 7'b1001000 || D_type == 7'b1001010 ||
							  D_type == 7'b1001111 || D_type == 7'b1010011 || D_type == 7'b1010111 || D_type == 7'b1011000) ? 1'b1 : // 添加自定义乘法type判断
							  1'b0;
	 
endmodule
