`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: controller
// Description: main control decoder (MIPS-C integer subset used by the lab).
//   R-type: add 20, addu 21, sub 22, subu 23, and 24, or 25, xor 26, nor 27,
//           slt 2A, sltu 2B, sll 00, srl 02, sra 03, sllv 04, srlv 06,
//           srav 07, jr 08, jalr 09
//   I-type: addi 08, addiu 09, andi 0C, ori 0D, xori 0E, lui 0F, lw 23,
//           sw 2B, beq 04, bne 05
//   J-type: j 02, jal 03
//   add/addi and sub/subu share one datapath: the lab rules say addition and
//   subtraction are unsigned and never trap, so no overflow exception exists.
//   RegDst : 0 = rt, 1 = rd;  RegRa overrides A3 with $31
//   MemtoReg: 0 = ALU, 1 = DM; PCtoReg overrides WD with PC+8 (link)
//   t_rs / t_rt : cycles from the D stage until that source is really read
//   t           : cycles from the D stage until the result can be forwarded
//////////////////////////////////////////////////////////////////////////////////
module Controller(
    input  [5:0]  OpCode,
    input  [5:0]  Funct,
    output reg [4:0]  NPC_sel,
    output reg        RegWrite,
    output reg        EXTop,
    output reg [1:0]  ALUsrc,
    output reg        RegDst,
    output reg        MemtoReg,
    output reg        PCtoReg,
    output reg        RegRa,
    output reg [6:0]  Type,
    output reg [3:0]  t_rs,
    output reg [3:0]  t_rt,
    output reg [3:0]  t,
	 output reg mffix,
	 output reg start
    );

// operation codes, shared with alu.v and cmp.v
parameter ADDU  = 7'b0000000,
          SUBU  = 7'b0000001,
          ADDIU = 7'b0000010,
          XORI  = 7'b0000011,
          LUI   = 7'b0000100,
          LW    = 7'b0000101,
          SW    = 7'b0000110,
          BEQ   = 7'b0000111,
          BNE   = 7'b0001000,
          J     = 7'b0001001,
          JAL   = 7'b0001010,   // isPCplus8 is hard-wired to this code
          JR    = 7'b0001011,
          JALR  = 7'b0001100,   // ... and to this one
          ORI   = 7'b0001101,
          ANDO  = 7'b0001110,
          ORO   = 7'b0001111,
          XORO  = 7'b0010000,
          NORO  = 7'b0010001,
          ANDI  = 7'b0010010,
          SLL   = 7'b0010011,
          SRL   = 7'b0010100,
          SRA   = 7'b0010101,
          SLLV  = 7'b0010110,
          SRLV  = 7'b0010111,
          SRAV  = 7'b0011000,
          SLT   = 7'b0011001,
          SLTU  = 7'b0011010,
			 LH	 = 7'b0011011, // load halfword
			 LB	 = 7'b0011100, // load byte
			 SH	 = 7'b0011101, // store halfword
			 SB	 = 7'b0011110, // store byte
			 
			 // MDU
			 MULT = 7'b0110000,
			 MULTU = 7'b0110001,
			 DIV = 7'b0110010,
			 DIVU = 7'b0110011,
			 
			 MFHI = 7'b0110100,
			 MFLO = 7'b0110101,
			 MTHI = 7'b0110110,
			 MTLO = 7'b0110111,
			 
			 //DEFINE = 6'bxxxxxx;
			 BLEZALC = 7'b1000000,
			 MULTC	= 7'b1000001,
			 LWLD		= 7'b1000010,
			 BGEZALR	= 7'b1000011,
			 MSUB		= 7'b1000100,
			 LHSB		= 7'b1000101,
			 CLZ		= 7'b1000110,
			 LHSH		= 7'b1000111,
			 BDS		= 7'b1001000,
			 LHONEZ	= 7'b1001001,
			 SHL		= 7'b1001010,
			 BEZAL	= 7'b1001011,
			 SBC		= 7'b1001100,
			 LWM		= 7'b1001101,
			 JAP		= 7'b1001110,
			 FDIV		= 7'b1001111,
			 LWMX		= 7'b1010000,
			 JABS		= 7'b1010001,
			 LWER		= 7'b1010010,
			 FMULTU	= 7'b1010011,
			 JMV		= 7'b1010100,
			 CRT		= 7'b1010101,
			 LPX		= 7'b1010110,
			 MADD		= 7'b1010111,
			 MRB		= 7'b1011000,
			 BEL		= 7'b1011001,
			 LNB		= 7'b1011010,
			 
          NOP   = 7'b0111111;
			 
// ------- 修改Controller会同步到各级 -------

always @(*) begin
    // default: a nop reads nothing and writes nothing
    NPC_sel  = 5'b00000;
    RegWrite = 1'b0;
    EXTop    = 1'b0;
    ALUsrc   = 2'b00;
    RegDst   = 1'b0;
    MemtoReg = 1'b0;
    PCtoReg  = 1'b0;
    RegRa    = 1'b0;
    Type     = NOP;
    t_rs     = 4'hf;
    t_rt     = 4'hf;
    t        = 4'hf;
	 mffix	 = 1'b0; // E级数据选择，为0时选择ALU，为1时选择MDU
	 start 	 = 1'b0;
	 
    case (OpCode)
    // ------------------------------ R type ------------------------------
    6'b000000: begin
        RegDst = 1'b1;
        case (Funct)
        6'b100000: begin Type = ADDU; RegWrite = 1'b1; t_rs = 4'h1; t_rt = 4'h1; t = 4'h2; end // add
        6'b100001: begin Type = ADDU; RegWrite = 1'b1; t_rs = 4'h1; t_rt = 4'h1; t = 4'h2; end // addu
        6'b100010: begin Type = SUBU; RegWrite = 1'b1; t_rs = 4'h1; t_rt = 4'h1; t = 4'h2; end // sub
        6'b100011: begin Type = SUBU; RegWrite = 1'b1; t_rs = 4'h1; t_rt = 4'h1; t = 4'h2; end // subu
        6'b100100: begin Type = ANDO; RegWrite = 1'b1; t_rs = 4'h1; t_rt = 4'h1; t = 4'h2; end // and
        6'b100101: begin Type = ORO;  RegWrite = 1'b1; t_rs = 4'h1; t_rt = 4'h1; t = 4'h2; end // or
        6'b100110: begin Type = XORO; RegWrite = 1'b1; t_rs = 4'h1; t_rt = 4'h1; t = 4'h2; end // xor
        6'b100111: begin Type = NORO; RegWrite = 1'b1; t_rs = 4'h1; t_rt = 4'h1; t = 4'h2; end // nor
        6'b101010: begin Type = SLT;  RegWrite = 1'b1; t_rs = 4'h1; t_rt = 4'h1; t = 4'h2; end // slt
        6'b101011: begin Type = SLTU; RegWrite = 1'b1; t_rs = 4'h1; t_rt = 4'h1; t = 4'h2; end // sltu
        6'b000000: begin Type = SLL;  RegWrite = 1'b1; t_rs = 4'hf; t_rt = 4'h1; t = 4'h2; end // sll
        6'b000010: begin Type = SRL;  RegWrite = 1'b1; t_rs = 4'hf; t_rt = 4'h1; t = 4'h2; end // srl
        6'b000011: begin Type = SRA;  RegWrite = 1'b1; t_rs = 4'hf; t_rt = 4'h1; t = 4'h2; end // sra
        6'b000100: begin Type = SLLV; RegWrite = 1'b1; t_rs = 4'h1; t_rt = 4'h1; t = 4'h2; end // sllv
        6'b000110: begin Type = SRLV; RegWrite = 1'b1; t_rs = 4'h1; t_rt = 4'h1; t = 4'h2; end // srlv
        6'b000111: begin Type = SRAV; RegWrite = 1'b1; t_rs = 4'h1; t_rt = 4'h1; t = 4'h2; end // srav
        6'b001000: begin Type = JR;   NPC_sel = 5'b00011; t_rs = 4'h0; end                            // jr
        6'b001001: begin Type = JALR; NPC_sel = 5'b00011; RegWrite = 1'b1; PCtoReg = 1'b1;
                          t_rs = 4'h0; t = 4'h0; end                                                // jalr
        6'b011000: begin Type = MULT; start = 1'b1; t_rs = 4'h1; t_rt = 4'h1; t = 4'hf; end
		  6'b011001: begin Type = MULTU;start = 1'b1; t_rs = 4'h1; t_rt = 4'h1; t = 4'hf; end
		  6'b011010: begin Type = DIV;  start = 1'b1; t_rs = 4'h1; t_rt = 4'h1; t = 4'hf; end
		  6'b011011: begin Type = DIVU; start = 1'b1; t_rs = 4'h1; t_rt = 4'h1; t = 4'hf; end
		  
		  6'b010000: begin Type = MFHI; RegWrite = 1'b1; RegDst = 1'b1; mffix = 1'b1; t_rs = 4'hf; t_rt = 4'hf; t = 4'h2; end
		  6'b010001: begin Type = MTHI; t_rs = 4'h1; t_rt = 4'hf; t = 4'hf; end
		  6'b010010: begin Type = MFLO; RegWrite = 1'b1; RegDst = 1'b1; mffix = 1'b1; t_rs = 4'hf; t_rt = 4'hf; t = 4'h2; end
		  6'b010011: begin Type = MTLO; t_rs = 4'h1; t_rt = 4'hf; t = 4'hf; end
		  
		  // -------------------------- DEFINE Type -------------------------------------------------------------------------
		  6'b110000: begin Type = MULTC; t_rs = 4'h1; t_rt = 4'h1; t = 4'hf; end  											// MULTC 由MDU内部根据rs>0决定是否start
		  6'b110001: begin Type = BGEZALR; RegWrite = 1'b1; PCtoReg = 1'b1; RegDst = 1'b1; NPC_sel = 5'b00100;
									t_rs = 4'h0; t_rt = 4'h0; t = 4'h0; end 															// BGEZALR
		  6'b110010: begin Type = MSUB; t_rs = 4'h1; t_rt = 4'h1; t = 4'hf; end 											// MSUB						
		  6'b110011: begin Type = CLZ; RegWrite = 1'b1; RegDst = 1'b1; t_rs = 4'h1; t_rt = 4'hf; t = 4'h2; end 	// CLZ
		  6'b110100: begin Type = BDS; t_rs = 4'h1; t_rt = 4'h1; t = 4'hf; end 												// BDS
		  6'b110101: begin Type = SHL; t_rs = 4'h1; t_rt = 4'h1; t = 4'hf; end 												// SHL
		  6'b110110: begin Type = BEZAL; RegWrite = 1'b1; PCtoReg = 1'b1; RegRa = 1'b1; NPC_sel = 5'b00011;
									t_rs = 4'h0; t_rt = 4'h0; t = 4'h0; end															// BEZAL
		  6'b110111: begin Type = SBC; RegWrite = 1'b1; RegDst = 1'b1; t_rs = 4'h1; t_rt = 4'h1; t = 4'h2; end 	// SBC
		  6'b111000: begin Type = FDIV; t_rs = 4'h1; t_rt = 4'h1; t = 4'hf; end												// FDIV
		  6'b111001: begin Type = FMULTU; t_rs = 4'h1; t_rt = 4'h1; t = 4'hf; end 											// FMULTU
		  //Q22与Q25重复，选择更符合P6新内容的Q25：
		  //6'b111010: begin Type = CRT; RegWrite = 1'b1; RegDst = 1'b1; t_rs = 4'h1; t_rt = 4'h1; t = 4'h2; end // CRT
		  6'b111011: begin Type = MADD; t_rs = 4'h1; t_rt = 4'h1; t = 4'hf; end												// MADD
		  6'b111010: begin Type = MRB; RegWrite = 1'b1; RegDst = 1'b1; mffix = 1'b1;
								 t_rs = 4'h1; t_rt = 4'h1; t = 4'h2; end												// MRB
		  default: ;
        endcase
    end
    // ------------------------------ I type ------------------------------
    6'b001000: begin Type = ADDIU; RegWrite = 1'b1; EXTop = 1'b1; ALUsrc = 2'b01; t_rs = 4'h1; t = 4'h2; end 	// addi
    6'b001001: begin Type = ADDIU; RegWrite = 1'b1; EXTop = 1'b1; ALUsrc = 2'b01; t_rs = 4'h1; t = 4'h2; end 	// addiu
    6'b001100: begin Type = ANDI;  RegWrite = 1'b1; ALUsrc = 2'b01; t_rs = 4'h1; t = 4'h2; end               	// andi
    6'b001101: begin Type = ORI;   RegWrite = 1'b1; ALUsrc = 2'b01; t_rs = 4'h1; t = 4'h2; end               	// ori
    6'b001110: begin Type = XORI;  RegWrite = 1'b1; ALUsrc = 2'b01; t_rs = 4'h1; t = 4'h2; end               	// xori
    6'b001111: begin Type = LUI;   RegWrite = 1'b1; ALUsrc = 2'b01; t_rs = 4'hf; t = 4'h2; end               	// lui
    6'b100000: begin Type = LB;	  RegWrite = 1'b1; ALUsrc = 2'b01; EXTop = 1'b1; MemtoReg = 1'b1;
							t_rs = 4'h1; t = 4'h3; end																						// lb
	 6'b100001: begin Type = LH;	  RegWrite = 1'b1; ALUsrc = 2'b01; EXTop = 1'b1; MemtoReg = 1'b1;
							t_rs = 4'h1; t = 4'h3; end																						// lh
	 6'b100011: begin Type = LW;    RegWrite = 1'b1; ALUsrc = 2'b01; EXTop = 1'b1; MemtoReg = 1'b1;
                     t_rs = 4'h1; t = 4'h3; end                                                        			// lw
    6'b101000: begin Type = SB; EXTop = 1'b1; ALUsrc = 2'b01;
							t_rs = 4'h1; t_rt = 4'h2; end																					// sb
	 6'b101001: begin Type = SH; EXTop = 1'b1; ALUsrc = 2'b01;
							t_rs = 4'h1; t_rt = 4'h2; end																					// sh
	 6'b101011: begin Type = SW; EXTop = 1'b1; ALUsrc = 2'b01;
                     t_rs = 4'h1; t_rt = 4'h2; end                                                     			// sw
    6'b000100: begin Type = BEQ;   NPC_sel = 5'b00010; t_rs = 4'h0; t_rt = 4'h0; end                          	// beq
    6'b000101: begin Type = BNE;   NPC_sel = 5'b00010; t_rs = 4'h0; t_rt = 4'h0; end                          	// bne
    
	 // ------------------------------ J type ------------------------------
    6'b000010: begin Type = J;     NPC_sel = 5'b00001; end                                                    	// j
    6'b000011: begin Type = JAL;   NPC_sel = 5'b00001; RegWrite = 1'b1; RegRa = 1'b1; PCtoReg = 1'b1;
                     t = 4'h0; end                                                                     			// jal
	 //6'bxxxxxx : begin Type = DEFINE; NPC_sel = ...; RegWrite = ...; t_rs = ...; t_rt = ...; t = ...; end 		// DEFINE
	 6'b110000: begin Type = BLEZALC; RegWrite = 1'b1; PCtoReg = 1'b1; RegRa = 1'b1; NPC_sel = 5'b00010;
							t_rs = 4'h0; t_rt = 4'hf; t = 4'h0; end 																	// blezalc
	 6'b110001: begin Type = LWLD; RegWrite = 1'b1; ALUsrc = 2'b01; EXTop = 1'b1; MemtoReg = 1'b1; 
							t_rs = 4'h1; t_rt = 4'hf; t = 4'h2; end 																	// lwld
	 6'b110010: begin Type = LHSB; RegWrite = 1'b1; ALUsrc = 2'b01; EXTop = 1'b1; MemtoReg = 1'b1; 
							t_rs = 4'h1; t_rt = 4'hf; t = 4'h3; end																	// lhsb
	 6'b110011: begin Type = LHSH; RegWrite = 1'b1; ALUsrc = 2'b01; EXTop = 1'b1; MemtoReg = 1'b1; 
							t_rs = 4'h1; t_rt = 4'hf; t = 4'h3; end 																	// lhsh
	 6'b110100: begin Type = LHONEZ; RegWrite = 1'b1; ALUsrc = 2'b01; EXTop = 1'b1; MemtoReg = 1'b1;
							t_rs = 4'h1; t_rt = 4'hf; t = 4'h3; end 																	// lhonez
	 6'b110101: begin Type = LWM; RegWrite = 1'b1; ALUsrc = 2'b01; EXTop = 1'b1; MemtoReg = 1'b1;
							t_rs = 4'h1; t_rt = 4'h2; t = 4'h3; end																	// LWM
	 6'b110110: begin Type = JAP; RegWrite = 1'b1; NPC_sel = 5'b00001;
							t_rs = 4'h0; t_rt = 4'hf; t = 4'h3; end																	// JAP
	 6'b110111: begin Type = LWMX; RegWrite = 1'b1; ALUsrc = 2'b01; EXTop = 1'b1; MemtoReg = 1'b1;
							t_rs = 4'h1; t_rt = 4'h2; t = 4'h3; end																	// LWMX
	 6'b111000: begin Type = JABS; NPC_sel = 5'b10001; t_rs = 4'h0; t_rt = 4'h0; t = 4'h0; end 						// JABS
	 6'b111001: begin Type = LWER; RegWrite = 1'b1; ALUsrc = 2'b01; EXTop = 1'b1; MemtoReg = 1'b1;
							t_rs = 4'h1; t_rt = 4'h2; t = 4'h3; end																	// LWER
	 //与Q26冲突
	 //6'b111010: begin Type = JMV; NPC_sel = 5'b10010; t_rs = 4'h0; t_rt = 4'h0; t = 4'h0; end						// JMV
	 //与Q27冲突
	 //6'b111011: begin Type = LPX; RegWrite = 1'b1; ALUsrc = 2'b01; EXTop = 1'b1; MemtoReg = 1'b1; 
	 //					t_rs = 4'h1; t_rt = 4'hf; t = 4'h3; end																	// LPX
	 6'b111010: begin Type = BEL; RegWrite = 1'b1; PCtoReg = 1'b1; NPC_sel = 5'b00010;
							t_rs = 4'h0; t_rt = 4'h0; t = 4'h0; end 																	// BEL
	 6'b111011: begin Type = LNB; RegWrite = 1'b1; ALUsrc = 2'b01; EXTop = 1'b1;
							t_rs = 4'h1; t_rt = 4'h2; t = 4'h3; end																	// LNB
	 default: ;
    endcase
end

endmodule
