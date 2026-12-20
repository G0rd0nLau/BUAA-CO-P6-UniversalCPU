`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date:    09:31:16 12/16/2026 
// Design Name: 
// Module Name:    DE 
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
module DE(
    input [31:0] addr,
    input [31:0] data,
    input [6:0] type,
    output [31:0] fixed_data
    );
 

parameter 	// DEFINE_L = 6'bxxxxxx,
				LW = 7'b0000101,
				LH = 7'b0011011,
            LB = 7'b0011100,
				LHSB = 7'b1000101,
				LHSH = 7'b1000111,
				LHONEZ = 7'b1001001,
				LWMX = 7'b1010000;

wire [15:0] half_data;
wire [7:0] byte_data;

wire word_type = (type == LW || type == LWMX/* type == DEFINE_W*/);
wire half_type = (type == LH || type == LHSH || type == LHONEZ/* || type == DEFINE_H*/);
wire byte_type = (type == LB || type == LHSB/* || type == DEFINE_B*/);

assign half_data = (half_type && addr[1] == 1'b0) ? data[15:0] : 
                   (half_type && addr[1] == 1'b1) ? data[31:16] : 
						 16'h0000;

assign byte_data = (byte_type && addr[1:0] == 2'b00) ? data[7:0] : 
                   (byte_type && addr[1:0] == 2'b01) ? data[15:8] : 
                   (byte_type && addr[1:0] == 2'b10) ? data[23:16] : 
                   (byte_type && addr[1:0] == 2'b11) ? data[31:24] : 
						 8'h00;                       
                       
assign fixed_data = (word_type) ? data :
                    (half_type) ? {{16{half_data[15]}}, half_data} : 
                    (byte_type) ? {{24{byte_data[7]}}, byte_data} : 
						  data;
						  

endmodule
