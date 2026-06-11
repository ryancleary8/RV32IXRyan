/*
 * Ryan_ISA
 * File: rv32i_xryan_pkg.sv
 * Author: Ryan Cleary
 * Copyright (c) 2026 Ryan Cleary
 * License: MIT; see LICENSE.
 *
 * Purpose:
 *   Define shared RV32I and XRyan opcode, function, immediate, and ALU constants.
 */

// =============================================================================
// rv32i_xryan_pkg.sv — ISA encoding constants for RV32IXRyan
// =============================================================================
// This package centralises every opcode, funct3, and funct7 constant used
// across the RTL.  Import it with:  import rv32i_xryan_pkg::*;
// =============================================================================

package rv32i_xryan_pkg;

  // ---------------------------------------------------------------------------
  // RV32I standard opcodes (bits [6:0])
  // ---------------------------------------------------------------------------
  parameter logic [6:0] OP_LUI    = 7'b0110111;
  parameter logic [6:0] OP_AUIPC  = 7'b0010111;
  parameter logic [6:0] OP_JAL    = 7'b1101111;
  parameter logic [6:0] OP_JALR   = 7'b1100111;
  parameter logic [6:0] OP_BRANCH = 7'b1100011;
  parameter logic [6:0] OP_LOAD   = 7'b0000011;
  parameter logic [6:0] OP_STORE  = 7'b0100011;
  parameter logic [6:0] OP_IMM    = 7'b0010011;   // I-type ALU
  parameter logic [6:0] OP_REG    = 7'b0110011;   // R-type ALU
  parameter logic [6:0] OP_FENCE  = 7'b0001111;
  parameter logic [6:0] OP_SYSTEM = 7'b1110011;

  // ---------------------------------------------------------------------------
  // XRyan custom opcodes
  // RISC-V reserves custom-0 (0b0001011) and custom-1 (0b0101011) for
  // non-standard extensions that will never be standardised.
  // We use CUSTOM0 for single-cycle instructions and
  //         CUSTOM1 for multi-cycle instructions (DIV).
  // ---------------------------------------------------------------------------
  parameter logic [6:0] OP_CUSTOM0 = 7'b0001011;  // MAX, MIN, MUL, SQUARE, DOT
  parameter logic [6:0] OP_CUSTOM1 = 7'b0101011;  // DIV

  // ---------------------------------------------------------------------------
  // XRyan funct3 assignments (CUSTOM0 opcode)
  // ---------------------------------------------------------------------------
  parameter logic [2:0] F3_MAX    = 3'b000;
  parameter logic [2:0] F3_MIN    = 3'b001;
  parameter logic [2:0] F3_MUL    = 3'b010;
  parameter logic [2:0] F3_SQUARE = 3'b011;  // rs2 field ignored by hardware
  parameter logic [2:0] F3_DOT    = 3'b100;

  // ---------------------------------------------------------------------------
  // XRyan funct3 assignments (CUSTOM1 opcode)
  // ---------------------------------------------------------------------------
  parameter logic [2:0] F3_DIV    = 3'b000;

  // ---------------------------------------------------------------------------
  // funct7 for XRyan instructions (bits [31:25])
  // All custom instructions use funct7 = 7'b0000001 as a "XRyan marker"
  // so accidental decoding of malformed RV32I instructions is avoided.
  // ---------------------------------------------------------------------------
  parameter logic [6:0] XRYAN_F7  = 7'b0000001;

  // ---------------------------------------------------------------------------
  // RV32I ALU operation codes (internal, not architectural)
  // ---------------------------------------------------------------------------
  typedef enum logic [3:0] {
    ALU_ADD  = 4'd0,
    ALU_SUB  = 4'd1,
    ALU_AND  = 4'd2,
    ALU_OR   = 4'd3,
    ALU_XOR  = 4'd4,
    ALU_SLL  = 4'd5,
    ALU_SRL  = 4'd6,
    ALU_SRA  = 4'd7,
    ALU_SLT  = 4'd8,
    ALU_SLTU = 4'd9,
    ALU_MAX  = 4'd10,
    ALU_MIN  = 4'd11,
    ALU_MUL  = 4'd12,
    ALU_SQR  = 4'd13,
    ALU_DOT  = 4'd14,
    ALU_DIV  = 4'd15
  } alu_op_t;

  // ---------------------------------------------------------------------------
  // PC source select
  // ---------------------------------------------------------------------------
  typedef enum logic [1:0] {
    PC_PLUS4  = 2'd0,
    PC_BRANCH = 2'd1,
    PC_JALR   = 2'd2,
    PC_JAL    = 2'd3
  } pc_src_t;

  // ---------------------------------------------------------------------------
  // Write-back source select
  // ---------------------------------------------------------------------------
  typedef enum logic [1:0] {
    WB_ALU  = 2'd0,
    WB_MEM  = 2'd1,
    WB_PC4  = 2'd2,
    WB_IMM  = 2'd3
  } wb_src_t;

  // ---------------------------------------------------------------------------
  // Branch condition codes (funct3)
  // ---------------------------------------------------------------------------
  parameter logic [2:0] BEQ  = 3'b000;
  parameter logic [2:0] BNE  = 3'b001;
  parameter logic [2:0] BLT  = 3'b100;
  parameter logic [2:0] BGE  = 3'b101;
  parameter logic [2:0] BLTU = 3'b110;
  parameter logic [2:0] BGEU = 3'b111;

endpackage
