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
    input [6:0] type,
	 input start,
	 output busy,
    output [31:0] outputB
    );

reg [31:0] HI;
reg [31:0] LO;
reg [3:0] count;

parameter 	MULT = 7'b0110000,
				MULTU = 7'b0110001,
				DIV = 7'b0110010,
				DIVU = 7'b0110011,
				MFHI = 7'b0110100,
				MFLO = 7'b0110101,
				MTHI = 7'b0110110,
				MTLO = 7'b0110111,
				
				MULTC = 7'b1000001,
				MSUB 	= 7'b1000100,
				BDS 	= 7'b1001000,
				SHL	= 7'b1001010,
				FDIV	= 7'b1001111,
				FMULTU = 7'b1010011,
				MADD	= 7'b1010111,
				MRB	= 7'b1011000;

wire fixed_start;

//----------------------------------------------------

integer i;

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

wire is_fdiv = (type == FDIV);
wire fdiv_start = (is_fdiv);

wire is_fmultu = (type == FMULTU);
reg [63:0] fmultu_product;
reg fmultu_found_zero;
wire fmultu_start = (is_fmultu);
integer fmultu_highest_one, fmultu_lowest_zero, fmultu_flip;

reg signed [63:0] madd_product;
reg [63:0] madd_result;

wire mrb_start = (type == MRB);
wire [31:0] mrb_sum = inputA + LO;
wire [31:0] mrb_tmp = (mrb_sum << LO[4:0]) | (mrb_sum >> (32 - LO[4:0]));
wire [63:0] mrb_product = mrb_tmp * inputB;
reg [63:0] mrb_reversed;

//----------------------------------------------------

assign fixed_start = start || multc_start || msub_start || bds_start || fdiv_start || fmultu_start ||
							mrb_start;

assign outputB = 	(type == MFHI) ? HI :
						(type == MFLO) ? LO :
						(type == MRB) ? mrb_tmp :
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
			FDIV : begin
				if (inputB != 32'h00000000) begin
					HI <= $signed(inputA) % $signed(inputB);
					LO <= $signed(inputA) / $signed(inputB);
				end
			end
			FMULTU : begin
				 fmultu_product = {32'b0, inputA} * {32'b0, inputB};
				 if (fmultu_product[63:32] != 0) begin
						fmultu_highest_one = 0;
						fmultu_lowest_zero = 0;
						fmultu_found_zero = 0;
						for (i = 0; i < 64; i = i + 1) begin
							if (fmultu_product[i]) fmultu_highest_one = i;
							if (~fmultu_found_zero && ~fmultu_product[i]) begin
								fmultu_lowest_zero = i;
								fmultu_found_zero = 1;
							end
						end
						fmultu_flip = (fmultu_highest_one >= fmultu_lowest_zero) ? fmultu_highest_one - fmultu_lowest_zero : fmultu_lowest_zero - fmultu_highest_one;
						fmultu_product = fmultu_product ^ (64'b1 << fmultu_flip);
				 end
				 {HI, LO} <= fmultu_product;
			end
			MADD : begin
				madd_product = $signed(inputA) * $signed(inputB);
				madd_result = {HI, LO} + madd_product;
				{HI, LO} <= madd_result;
			end
			MRB : begin
				for (i = 0; i < 64; i = i + 1) mrb_reversed[i] = mrb_product[(i/8)*8 + 7 - i % 8];
				{HI, LO} <= mrb_reversed;
			end
			default : ;
		endcase
		
		if (fixed_start) begin
			case (type)
				MULT, MULTU : count <= 4'h5;
				DIV, DIVU	: count <= 4'ha;
				FDIV			: count <= 4'h3; // 3周期
				FMULTU		: count <= 4'h3; // 3周期
				MADD			: count <= 4'h5;
				// DEFINE	: count <= 4'hx; // x周期
				default		: count <= 4'h0;
			endcase
		end else if (count != 4'h0) begin
			count <= count - 4'h1;
		end
	end
		
end

endmodule
