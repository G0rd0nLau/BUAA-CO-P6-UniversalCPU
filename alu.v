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
    input  wire [6:0]  type,
    output reg  [31:0] outputA
    );

parameter 	// DEFINE = 6'bXXXXXX,
				ADDU  	= 7'b0000000,
				SUBU  	= 7'b0000001,
				ADDIU 	= 7'b0000010,
				XORI  	= 7'b0000011,
				LUI   	= 7'b0000100,
				LW    	= 7'b0000101,
				SW    	= 7'b0000110,
				ORI   	= 7'b0001101,
				ANDO  	= 7'b0001110,
				ORO   	= 7'b0001111,
				XORO  	= 7'b0010000,
				NORO  	= 7'b0010001,
				ANDI  	= 7'b0010010,
				SLL   	= 7'b0010011,
				SRL   	= 7'b0010100,
				SRA   	= 7'b0010101,
				SLLV  	= 7'b0010110,
				SRLV  	= 7'b0010111,
				SRAV  	= 7'b0011000,
				SLT   	= 7'b0011001,
				SLTU  	= 7'b0011010,
				LH	 	= 7'b0011011, // load halfword
				LB	 	= 7'b0011100, // load byte
				SH	 	= 7'b0011101, // store halfword
				SB	 	= 7'b0011110, // store byte
				
				BLEZALC 	= 7'b1000000,
				LWLD		= 7'b1000010,
				LHSB		= 7'b1000101,
				CLZ		= 7'b1000110,
				LHSH		= 7'b1000111,
				LHONEZ	= 7'b1001001,
				SBC		= 7'b1001100,
				LWM		= 7'b1001101,
				JAP		= 7'b1001110,
				LWMX 		= 7'b1010000,
				LWER		= 7'b1010010,
				CRT		= 7'b1010101,
				LPX		= 7'b1010110,
				BEL		= 7'b1011001,
				LNB		= 7'b1011010;
				
integer i;
reg [31:0] clz_count;
reg clz_found;

reg [7:0] sbc_bytes [0:3];
integer sbc_counts [0:3];
integer j, k, sbc_temp_count;
reg [7:0] sbc_temp_byte;
always @(*) begin
	for (i = 0; i < 4; i = i + 1) begin
		sbc_bytes[i] = inputA >> (i << 3);
		sbc_counts[i] = 0;
		for (k = 0; k < 8; k = k + 1) sbc_counts[i] = sbc_counts[i] + sbc_bytes[i][k];
	end
	for (i = 0; i < 3; i = i + 1) begin
		for (j = 0; j < 3 - i; j = j + 1) begin
			if ((inputB[0] && sbc_counts[j] > sbc_counts[j+1]) || (~inputB[0] && sbc_counts[j] < sbc_counts[j+1])) begin
				sbc_temp_byte = sbc_bytes[j];
				sbc_bytes[j] = sbc_bytes[j+1];
				sbc_bytes[j+1] = sbc_temp_byte;
				
				sbc_temp_count = sbc_counts[j];
				sbc_counts[j] = sbc_counts[j+1];
				sbc_counts[j+1] = sbc_temp_count;
			end
		end
	end
end

reg [31:0] crt_rotated_rs, crt_rotated_rt, crt_sum_rs, crt_sum_rt;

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
	 SBC						: outputA = {sbc_bytes[3], sbc_bytes[2], sbc_bytes[1], sbc_bytes[0]};
	 LWM						: outputA = inputA + inputB;
	 JAP						: outputA = inputA;
	 LWMX						: outputA = inputA + inputB;
	 LWER						: outputA = inputA + inputB;
	 CRT : begin
		crt_rotated_rs = inputA;
		crt_rotated_rt = inputB;
		crt_sum_rs = 0;
		crt_sum_rt = 0;
		for (i = 0; i < 32; i = i + 1) begin
			crt_sum_rs = crt_sum_rs + crt_rotated_rs;
			crt_sum_rt = crt_sum_rt + crt_rotated_rt;
			crt_rotated_rs = {crt_rotated_rs[0], crt_rotated_rs[31:1]};
			crt_rotated_rt = {crt_rotated_rt[0], crt_rotated_rt[31:1]};
		end
		if ($signed(crt_sum_rs) < $signed(crt_sum_rt)) outputA = 32'hffffffff;
		else if ($signed(crt_sum_rs) > $signed(crt_sum_rt)) outputA = 32'd1;
		else outputA = 32'd0;
	 end
	 LPX						: outputA = inputA + inputB;
	 LNB						: outputA = inputA + inputB;
	 default : outputA = 32'h00000000;   // j / jal / jr / jalr / nop
    endcase
end

endmodule
