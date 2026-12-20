`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: CMP
// Description: operand comparator used by beq / bne in the D stage.
//////////////////////////////////////////////////////////////////////////////////
module CMP(
    input  wire [31:0] inputA,
    input  wire [31:0] inputB,
    input  wire [6:0]  type,
	 //input  wire [15:0] imm16,
    output wire        zero
    );

parameter 	// DEFINE = 6'bXXXXXX,
				JR = 7'b0001011,
				JALR = 7'b0001100,
				BEQ = 7'b0000111,
				BNE = 7'b0001000,
				BLEZALC  = 7'b1000000,
				BGEZALR  = 7'b1000011,
				BEZAL	   = 7'b1001011,
				BEL		= 7'b1011001;
		
integer i;
reg [5:0] bel_count;
reg [5:0] bel_idx;

always @(*) begin
	bel_count = 6'd0;
	bel_idx = 6'd0;
	for (i = 0; i < 4; i = i + 1) begin
		if (inputA[8*i +: 8] == inputB[8*i +: 8]) begin
			bel_count = bel_count + 1;
			bel_idx = i;
		end
	end
end

assign zero = 	((type == JR) || (type == JALR)) ? 1'b1 :
					((type == BEQ) && (inputA == inputB)) ? 1'b1 :
					((type == BNE) && (inputA != inputB)) ? 1'b1 :
					((type == BLEZALC) && ($signed(inputA) <= 0)) ? 1'b1 :
					((type == BGEZALR) && ($signed(inputA) >= 0)) ? 1'b1 :
					((type == BEZAL) && (inputB == 0)) ? 1'b1 :
					((type == BEL) && (bel_count == 1)) ? 1'b1 :
					//((type == DEFINE) && (judge)) ? 1'b1 :
					1'b0;

endmodule
