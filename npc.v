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
    input  wire [31:0] RD1,
    input  wire [31:0] RD2,
    input  wire [2:0]  NPC_sel,
    input  wire        zero,
    output wire [31:0] npc
    );

parameter PCPLUS4  = 3'b000,
          IMM26    = 3'b001,
          TARGETRD1 = 3'b010,
          IMM16    = 3'b011,
			 TARGETRD2 = 3'b100,
			 JABS			= 3'b101;

wire [31:0] sign_ext;
wire [31:0] NPC_PCplus4;
wire [31:0] NPC_imm16;
wire [31:0] NPC_imm26;
wire [31:0] NPC_RD1;
wire [31:0] NPC_RD2;
wire [31:0] NPC_JABS;

wire signed [32:0] jabs_diff = $signed({RD1[31], RD1}) - $signed({RD2[31], RD2});
wire [32:0] jabs_dist = jabs_diff < 0 ? -jabs_diff : jabs_diff;


assign sign_ext = {{14{imm16[15]}}, imm16, 2'b00}; // sign extend, then x4
assign NPC_PCplus4 = F_PC + 32'h00000004;
assign NPC_imm16 = F_PC + sign_ext;               // delay slot: the branch sits in D, so F_PC is already branch_PC+4
assign NPC_imm26 = {F_PC[31:28], imm26, 2'b00};   // the upper 4 bits come from PC+4
assign NPC_RD1 = RD1;
assign NPC_RD2 = RD2;
assign NPC_JABS = NPC_imm16 + {jabs_dist[29:0], 2'b00};

assign npc = (NPC_sel == PCPLUS4)  ? NPC_PCplus4 :
             (NPC_sel == IMM26)    ? NPC_imm26   :
             (NPC_sel == TARGETRD1 && zero) ? NPC_RD1 :
             (NPC_sel == IMM16 && zero) ? NPC_imm16 :
				 (NPC_sel == TARGETRD2 && zero) ? NPC_RD2 :
				 (NPC_sel == JABS) ? NPC_JABS :
             NPC_PCplus4;

endmodule
