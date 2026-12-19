`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: alu
// Description: 32-bit ALU. The operation code (Type) is decoded by controller.v.
//              inputA = rs, inputB = rt (or the extended immediate when ALUsrc=1),
//              shamt  = instruction[10:6] for the sll / srl / sra group.
//////////////////////////////////////////////////////////////////////////////////
module ALU(
    input  wire [31:0] inputA,
    input  wire [31:0] inputB,
    input  wire [4:0]  shamt,
	 input  wire [15:0] imm16,
    input  wire [5:0]  type,
    output reg  [31:0] outputA
    );

parameter 	// DEFINE = 6'bXXXXXX,
				ADDU  	= 6'b000000,
				SUBU  	= 6'b000001,
				ADDIU 	= 6'b000010,
				XORI  	= 6'b000011,
				LUI   	= 6'b000100,
				LW    	= 6'b000101,
				SW    	= 6'b000110,
				ORI   	= 6'b001101,
				ANDO  	= 6'b001110,
				ORO   	= 6'b001111,
				XORO  	= 6'b010000,
				NORO  	= 6'b010001,
				ANDI  	= 6'b010010,
				SLL   	= 6'b010011,
				SRL   	= 6'b010100,
				SRA   	= 6'b010101,
				SLLV  	= 6'b010110,
				SRLV  	= 6'b010111,
				SRAV  	= 6'b011000,
				SLT   	= 6'b011001,
				SLTU  	= 6'b011010,
				LH	 	= 6'b011011, // load halfword
				LB	 	= 6'b011100, // load byte
				SH	 	= 6'b011101, // store halfword
				SB	 	= 6'b011110, // store byte
				
				BLEZALC 	= 6'b100001,
				LWLD		= 6'b100011,
				LHSB		= 6'b100110,
				CLZ		= 6'b100111,
				LHSH		= 6'b101000,
				LHONEZ	= 6'b101010;
				
integer i;
reg [31:0] clz_count;
reg clz_found;

always @(*) begin
    case (type)
    ADDU, ADDIU, LW, SW, LH, LB, SH, SB : outputA = inputA + inputB;
    SUBU                : outputA = inputA - inputB;
    XORI, XORO          : outputA = inputA ^ inputB;
    ORI,  ORO           : outputA = inputA | inputB;
    ANDO, ANDI          : outputA = inputA & inputB;
    NORO                : outputA = ~(inputA | inputB);
    LUI                 : outputA = inputB << 16;
    SLL                 : outputA = inputB << shamt;
    SRL                 : outputA = inputB >> shamt;
    SRA                 : outputA = $signed(inputB) >>> shamt;
    SLLV                : outputA = inputB << inputA[4:0];
    SRLV                : outputA = inputB >> inputA[4:0];
    SRAV                : outputA = $signed(inputB) >>> inputA[4:0];
    SLT                 : outputA = ($signed(inputA) < $signed(inputB)) ? 32'd1 : 32'd0;
    SLTU                : outputA = (inputA < inputB) ? 32'd1 : 32'd0;
	 // DEFINE : begin ... outputA = ... end
	 BLEZALC					: outputA = inputA;
	 LWLD						: outputA = inputA + inputB;
	 LHSB						: outputA = inputA + inputB;
	 CLZ : begin
		clz_count = 0;
		clz_found = 0;
		for (i = 31; i >= 0; i = i - 1) begin
			if (~clz_found && inputA[i] == 1'b0) clz_count = clz_count + 1;
			if (inputA[i] == 1'b1) clz_found = 1'b1;
		end
		if (inputA == 32'd0) outputA = 32'd32;
		else outputA = clz_count;
	 end
	 LHSH						: outputA = inputA + inputB;
	 LHONEZ 					: outputA = inputA + inputB;
	 default : outputA = 32'h00000000;   // j / jal / jr / jalr / nop
    endcase
end

endmodule
