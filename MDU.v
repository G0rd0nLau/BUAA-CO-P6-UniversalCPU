`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date:    20:07:07 12/16/2026 
// Design Name: 
// Module Name:    MDU 
// Project Name: 
// Target Devices: 
// Tool versions: 
// Description: 
//
// Dependencies: 
//
// Revision: 
// Revision 0.01 - File Created
// Additional Comments: 
//
//////////////////////////////////////////////////////////////////////////////////
module MDU(
    input clk,
    input reset,
    input [31:0] inputA,
    input [31:0] inputB,
    input [5:0] type,
	 input start,
	 output busy,
    output [31:0] outputB
    );

reg [31:0] HI;
reg [31:0] LO;
reg [3:0] count;

parameter 	MULT = 6'b110000,
				MULTU = 6'b110001,
				DIV = 6'b110010,
				DIVU = 6'b110011,
				MFHI = 6'b110100,
				MFLO = 6'b110101,
				MTHI = 6'b110110,
				MTLO = 6'b110111,
				
				MULTC = 6'b100010,
				MSUB 	= 6'b100101,
				BDS 	= 6'b101001,
				SHL	= 6'b101011;

wire fixed_start;

//----------------------------------------------------

wire is_multc = (type == MULTC);
wire multc_start = (is_multc && ($signed(inputA) > 0));

wire is_msub = (type == MSUB);
wire msub_start = (is_msub);
wire signed [63:0] msub_product = $signed(inputA) * $signed(inputB);
wire [63:0] msub_result = {HI, LO} - msub_product;

wire is_bds = (type == BDS);
wire bds_start = (is_bds);
wire [31:0] bds_larger = (inputA >= inputB) ? inputA : inputB;
wire [31:0] bds_smaller = (inputA >= inputB) ? inputB : inputA;

//----------------------------------------------------

assign fixed_start = start || multc_start || msub_start || bds_start;

assign outputB = 	(type == MFHI) ? HI :
						(type == MFLO) ? LO :
						32'h00000000;
						
assign busy = (count != 4'h0) || fixed_start;

always @(posedge clk) begin
	if (reset) begin
		HI <= 32'h00000000;
		LO <= 32'h00000000;
		count <= 4'h0;
	end else begin
		case (type)
			MULT  : {HI, LO} <= $signed(inputA) * $signed(inputB);
			MULTU : {HI, LO} <= {32'h00000000, inputA} * {32'h00000000,inputB};
			DIV   : begin
				if (inputB != 32'h00000000) begin
					HI <= $signed(inputA) % $signed(inputB);
					LO <= $signed(inputA) / $signed(inputB);
				end
			end
			DIVU  : begin
				if (inputB != 32'h00000000) begin
					HI <= inputA % inputB;
					LO <= inputA / inputB;
				end
			end
			MTHI : HI <= inputA;
			MTLO : LO <= inputA;
			// --- DEFINE ---
			MULTC : begin
				if (multc_start) begin
					{HI, LO} <= $signed(inputA) * $signed(inputB);
				end
			end
			MSUB : {HI, LO} <= msub_result;
			BDS : begin
				LO <= bds_larger / bds_smaller;
				HI <= bds_larger % bds_smaller;
			end
			SHL : begin
				LO = HI + LO;
				HI = LO - HI;
				LO = LO - HI;
			end
			default : ;
		endcase
		
		if (fixed_start) begin
			case (type)
				MULT, MULTU : count <= 4'h5;
				DIV, DIVU	: count <= 4'ha;
				default		: count <= 4'h0;
			endcase
		end else if (count != 4'h0) begin
			count <= count - 4'h1;
		end
	end
		
end

endmodule
