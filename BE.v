`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date:    10:36:12 12/16/2026 
// Design Name: 
// Module Name:    BE 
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
module BE(
    input [31:0] addr,
    input [31:0] data,
    input [6:0] type,
    output [3:0] MemByteWrite,
    output [31:0] fixed_data
    );

parameter 	SW = 7'b0000110,
				SH = 7'b0011101,
				SB = 7'b0011110,
				JAP 	= 7'b0101111;

wire word_type = (type == SW || type == JAP/*type == DEFINE_W*/);
wire half_type = (type == SH/*type == DEFINE_H*/);
wire byte_type = (type == SB/*type == DEFINE_B*/);

assign MemByteWrite =   (word_type) ? 4'b1111 :
								(half_type && addr[1] == 1'b0) ? 4'b0011 :
								(half_type && addr[1] == 1'b1) ? 4'b1100 :
								(byte_type && addr[1:0] == 2'b00) ? 4'b0001 :
								(byte_type && addr[1:0] == 2'b01) ? 4'b0010 :
								(byte_type && addr[1:0] == 2'b10) ? 4'b0100 :
								(byte_type && addr[1:0] == 2'b11) ? 4'b1000 : 
								4'b0000;
								
assign fixed_data = 		(word_type) ? data :
                        (half_type && addr[1] == 1'b0) ? {16'h0000, data[15:0]} : 
                        (half_type && addr[1] == 1'b1) ? {data[15:0], 16'h0000} : 
                        (byte_type && addr[1:0] == 2'b00) ? {24'h000000, data[7:0]} : 
                        (byte_type && addr[1:0] == 2'b01) ? {16'h0000, data[7:0], 8'h00} : 
                        (byte_type && addr[1:0] == 2'b10) ? {8'h00, data[7:0], 16'h0000} : 
                        (byte_type && addr[1:0] == 2'b11) ? {data[7:0], 24'h000000} : 
								data;

endmodule
