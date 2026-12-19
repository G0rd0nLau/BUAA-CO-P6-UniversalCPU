`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: CMP
// Description: operand comparator used by beq / bne in the D stage.
//////////////////////////////////////////////////////////////////////////////////
module CMP(
    input  wire [31:0] inputA,
    input  wire [31:0] inputB,
    input  wire [5:0]  type,
	 //input  wire [15:0] imm16,
    output wire        zero
    );

parameter 	// DEFINE = 6'bXXXXXX,
				JR = 6'b001011,
				JALR = 6'b001100,
				BEQ = 6'b000111,
				BNE = 6'b001000,
				BLEZALC = 6'b100001,
				BGEZALR = 6'b100100,
				BEZAL	  = 6'b101100;
		

assign zero = 	((type == JR) || (type == JALR)) ? 1'b1 :
					((type == BEQ) && (inputA == inputB)) ? 1'b1 :
					((type == BNE) && (inputA != inputB)) ? 1'b1 :
					((type == BLEZALC) && ($signed(inputA) <= 0)) ? 1'b1 :
					((type == BGEZALR) && ($signed(inputA) >= 0)) ? 1'b1 :
					((type == BEZAL) && (inputB == 0)) ? 1'b1 :
					//((type == DEFINE) && (judge)) ? 1'b1 :
					1'b0;

endmodule
