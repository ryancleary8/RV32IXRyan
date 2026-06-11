/*
 * Ryan_ISA
 * File: decoder.sv
 * Author: Ryan Cleary
 * Copyright (c) 2026 Ryan Cleary
 * License: MIT; see LICENSE.
 *
 * Purpose:
 *   Decode RV32I and XRyan instructions into datapath and memory control signals.
 */

// =============================================================================
// decoder.sv — Instruction decode + control signal generation for RV32IXRyan
// =============================================================================
// Decodes all RV32I instructions PLUS the six XRyan custom instructions.
// Outputs a flat set of control signals consumed by the datapath.
// =============================================================================

import rv32i_xryan_pkg::*;

module decoder (
    input  logic [31:0] instr,

    // ---- register file ----
    output logic [4:0]  rs1,
    output logic [4:0]  rs2,
    output logic [4:0]  rd,
    output logic        reg_we,       // register write enable

    // ---- immediate ----
    output logic [31:0] imm,

    // ---- ALU / execution ----
    output alu_op_t     alu_op,
    output logic        alu_src_b,    // 0=rs2, 1=imm
    output logic        is_multicycle,// 1 for DIV

    // ---- memory ----
    output logic        mem_we,       // data memory write enable
    output logic        mem_re,       // data memory read enable
    output logic [1:0]  mem_width,    // 00=byte, 01=half, 10=word
    output logic        mem_sign,     // 0=signed, 1=unsigned extension

    // ---- write-back ----
    output wb_src_t     wb_src,

    // ---- branch / jump ----
    output logic        is_branch,
    output logic        is_jal,
    output logic        is_jalr,
    output logic [2:0]  branch_op,    // BEQ/BNE/BLT/BGE/BLTU/BGEU

    // ---- misc ----
    output logic        illegal_instr
);

  // ---- Field extraction ----
  logic [6:0] opcode;
  logic [2:0] funct3;
  logic [6:0] funct7;

  assign opcode = instr[6:0];
  assign funct3 = instr[14:12];
  assign funct7 = instr[31:25];
  assign rs1    = instr[19:15];
  assign rs2    = instr[24:20];
  assign rd     = instr[11:7];

  // ---- Immediate generation ----
  always_comb begin
    unique case (opcode)
      OP_IMM, OP_LOAD, OP_JALR:                    // I-type
        imm = {{20{instr[31]}}, instr[31:20]};
      OP_STORE:                                      // S-type
        imm = {{20{instr[31]}}, instr[31:25], instr[11:7]};
      OP_BRANCH:                                     // B-type
        imm = {{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
      OP_LUI, OP_AUIPC:                              // U-type
        imm = {instr[31:12], 12'd0};
      OP_JAL:                                        // J-type
        imm = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};
      default:
        imm = 32'd0;
    endcase
  end

  // ---- Main decode ----
  always_comb begin
    // defaults (safe/NOP-like)
    reg_we        = 1'b0;
    alu_op        = ALU_ADD;
    alu_src_b     = 1'b0;
    is_multicycle = 1'b0;
    mem_we        = 1'b0;
    mem_re        = 1'b0;
    mem_width     = 2'b10;
    mem_sign      = 1'b0;
    wb_src        = WB_ALU;
    is_branch     = 1'b0;
    is_jal        = 1'b0;
    is_jalr       = 1'b0;
    branch_op     = 3'b000;
    illegal_instr = 1'b0;

    unique case (opcode)

      // ------------------------------------------------------------------
      // LUI
      // ------------------------------------------------------------------
      OP_LUI: begin
        reg_we    = 1'b1;
        wb_src    = WB_IMM;
      end

      // ------------------------------------------------------------------
      // AUIPC
      // ------------------------------------------------------------------
      OP_AUIPC: begin
        reg_we    = 1'b1;
        alu_op    = ALU_ADD;
        alu_src_b = 1'b1;   // PC + imm handled in datapath
        wb_src    = WB_ALU;
      end

      // ------------------------------------------------------------------
      // JAL
      // ------------------------------------------------------------------
      OP_JAL: begin
        reg_we = 1'b1;
        is_jal = 1'b1;
        wb_src = WB_PC4;
      end

      // ------------------------------------------------------------------
      // JALR
      // ------------------------------------------------------------------
      OP_JALR: begin
        reg_we  = 1'b1;
        is_jalr = 1'b1;
        wb_src  = WB_PC4;
      end

      // ------------------------------------------------------------------
      // BRANCH
      // ------------------------------------------------------------------
      OP_BRANCH: begin
        alu_op    = ALU_SUB;
        is_branch = 1'b1;
        branch_op = funct3;
      end

      // ------------------------------------------------------------------
      // LOAD
      // ------------------------------------------------------------------
      OP_LOAD: begin
        reg_we    = 1'b1;
        alu_op    = ALU_ADD;
        alu_src_b = 1'b1;
        mem_re    = 1'b1;
        wb_src    = WB_MEM;
        unique case (funct3)
          3'b000: begin mem_width = 2'b00; mem_sign = 1'b0; end  // LB
          3'b001: begin mem_width = 2'b01; mem_sign = 1'b0; end  // LH
          3'b010: begin mem_width = 2'b10; mem_sign = 1'b0; end  // LW
          3'b100: begin mem_width = 2'b00; mem_sign = 1'b1; end  // LBU
          3'b101: begin mem_width = 2'b01; mem_sign = 1'b1; end  // LHU
          default: illegal_instr = 1'b1;
        endcase
      end

      // ------------------------------------------------------------------
      // STORE
      // ------------------------------------------------------------------
      OP_STORE: begin
        alu_op    = ALU_ADD;
        alu_src_b = 1'b1;
        mem_we    = 1'b1;
        unique case (funct3)
          3'b000: mem_width = 2'b00;  // SB
          3'b001: mem_width = 2'b01;  // SH
          3'b010: mem_width = 2'b10;  // SW
          default: illegal_instr = 1'b1;
        endcase
      end

      // ------------------------------------------------------------------
      // I-type ALU (ADDI, SLTI, SLTIU, XORI, ORI, ANDI, SLLI, SRLI, SRAI)
      // ------------------------------------------------------------------
      OP_IMM: begin
        reg_we    = 1'b1;
        alu_src_b = 1'b1;
        unique case (funct3)
          3'b000: alu_op = ALU_ADD;
          3'b010: alu_op = ALU_SLT;
          3'b011: alu_op = ALU_SLTU;
          3'b100: alu_op = ALU_XOR;
          3'b110: alu_op = ALU_OR;
          3'b111: alu_op = ALU_AND;
          3'b001: alu_op = ALU_SLL;
          3'b101: alu_op = (funct7[5]) ? ALU_SRA : ALU_SRL;
          default: illegal_instr = 1'b1;
        endcase
      end

      // ------------------------------------------------------------------
      // R-type ALU (ADD, SUB, SLL, SLT, SLTU, XOR, SRL, SRA, OR, AND)
      // ------------------------------------------------------------------
      OP_REG: begin
        reg_we = 1'b1;
        unique case ({funct7[5], funct3})
          4'b0000: alu_op = ALU_ADD;
          4'b1000: alu_op = ALU_SUB;
          4'b0001: alu_op = ALU_SLL;
          4'b0010: alu_op = ALU_SLT;
          4'b0011: alu_op = ALU_SLTU;
          4'b0100: alu_op = ALU_XOR;
          4'b0101: alu_op = ALU_SRL;
          4'b1101: alu_op = ALU_SRA;
          4'b0110: alu_op = ALU_OR;
          4'b0111: alu_op = ALU_AND;
          default: illegal_instr = 1'b1;
        endcase
      end

      // ------------------------------------------------------------------
      // CUSTOM0 — XRyan single-cycle instructions
      // ------------------------------------------------------------------
      OP_CUSTOM0: begin
        if (funct7 == XRYAN_F7) begin
          reg_we = 1'b1;
          unique case (funct3)
            F3_MAX:    alu_op = ALU_MAX;
            F3_MIN:    alu_op = ALU_MIN;
            F3_MUL:    alu_op = ALU_MUL;
            F3_SQUARE: alu_op = ALU_SQR;  // rs2 is don't-care
            F3_DOT:    alu_op = ALU_DOT;
            default:   illegal_instr = 1'b1;
          endcase
        end else begin
          illegal_instr = 1'b1;
        end
      end

      // ------------------------------------------------------------------
      // CUSTOM1 — XRyan multi-cycle instructions (DIV)
      // ------------------------------------------------------------------
      OP_CUSTOM1: begin
        if (funct7 == XRYAN_F7 && funct3 == F3_DIV) begin
          reg_we        = 1'b1;
          alu_op        = ALU_DIV;
          is_multicycle = 1'b1;
        end else begin
          illegal_instr = 1'b1;
        end
      end

      // ------------------------------------------------------------------
      // FENCE / SYSTEM — treat as NOP for this educational design
      // ------------------------------------------------------------------
      OP_FENCE, OP_SYSTEM: begin
        // NOP: no register writes, no memory operations
      end

      default: begin
        illegal_instr = 1'b1;
      end

    endcase
  end

endmodule
