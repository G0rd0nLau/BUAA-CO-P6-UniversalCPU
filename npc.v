`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: npc
// Description: next PC selection.
//   jump  : j / jal
//   jr    : jr / jalr (target is rs)
//   branch: beq (zero) or bne (!zero), resolved in the D stage
//////////////////////////////////////////////////////////////////////////////////
module NPC (
    input  wire [31:0] F_PC,
    input  wire [15:0] imm16,
    input  wire [25:0] imm26,
    input  wire [31:0] inputA,
    input  wire [31:0] inputB,
    input  wire [4:0]  NPC_sel,
    input  wire        zero,
    output wire [31:0] npc
    );

parameter PCPLUS4   	= 5'b00000,
          IMM26     	= 5'b00001,
          IMM16     	= 5'b00010,
          TARGETRD1 	= 5'b00011,
          TARGETRD2 	= 5'b00100,
          JABS      	= 5'b10001,
			 JMV			= 5'b10010;

wire [31:0] sign_ext;
wire [31:0] NPC_PCplus4;
wire [31:0] NPC_imm16;
wire [31:0] NPC_imm26;
wire [31:0] NPC_RD1;
wire [31:0] NPC_RD2;

wire signed [32:0] jabs_diff = $signed({inputA[31], inputA}) - $signed({inputB[31], inputB});
wire [32:0] jabs_dist = jabs_diff < 0 ? -jabs_diff : jabs_diff;
wire [31:0] NPC_JABS;

wire [31:0] jmv_sum = inputA + inputB;
wire [31:0] NPC_JMV;

assign sign_ext = {{14{imm16[15]}}, imm16, 2'b00}; // sign extend, then x4
assign NPC_PCplus4 = F_PC + 32'h00000004;
assign NPC_imm16 = F_PC + sign_ext;               // delay slot: the branch sits in D, so F_PC is already branch_PC+4
assign NPC_imm26 = {F_PC[31:28], imm26, 2'b00};   // the upper 4 bits come from PC+4
assign NPC_RD1 = inputA;
assign NPC_RD2 = inputB;
assign NPC_JABS = NPC_imm16 + {jabs_dist[29:0], 2'b00};
assign NPC_JMV = NPC_imm16 + {jmv_sum[30:1], 2'b00};

assign npc = (NPC_sel == PCPLUS4)            ? NPC_PCplus4 :
             (NPC_sel == IMM26)              ? NPC_imm26   :
             (NPC_sel == IMM16 && zero)      ? NPC_imm16   :
             (NPC_sel == TARGETRD1 && zero)  ? NPC_RD1     :
             (NPC_sel == TARGETRD2 && zero)  ? NPC_RD2     :
             (NPC_sel == JABS)               ? NPC_JABS    :
				 (NPC_sel == JMV)						? NPC_JMV 	  :
             NPC_PCplus4;

endmodule
