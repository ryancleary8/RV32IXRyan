/*
 * Ryan_ISA
 * File: alu.sv
 * Author: Ryan Cleary
 * Copyright (c) 2026 Ryan Cleary
 * License: MIT; see LICENSE.
 *
 * Purpose:
 *   Implement RV32I ALU operations and XRyan single-cycle custom operations.
 */

// =============================================================================
// alu.sv — Arithmetic/Logic Unit for RV32IXRyan
// =============================================================================
// Handles all RV32I operations plus XRyan single-cycle operations:
//   MAX, MIN, MUL (32×32→32 lower), SQUARE, DOT (4×int8 dot product)
//
// Multi-cycle DIV is NOT handled here — it lives in div_unit.sv and is
// multiplexed into the writeback path by the top-level CPU.
// =============================================================================

import rv32i_xryan_pkg::*;

module alu (
    input  logic signed [31:0] a,        // operand A (rs1)
    input  logic signed [31:0] b,        // operand B (rs2 or imm)
    input  alu_op_t             alu_op,
    output logic        [31:0]  result,
    output logic                zero      // used by branch comparator
);

  // ---- Unsigned views ----
  logic [31:0] ua, ub;
  assign ua = $unsigned(a);
  assign ub = $unsigned(b);

  // ---- DOT product internals ----
  // rs1 = { a3[7:0], a2[7:0], a1[7:0], a0[7:0] }
  // rs2 = { b3[7:0], b2[7:0], b1[7:0], b0[7:0] }
  logic signed [7:0]  a0, a1, a2, a3;
  logic signed [7:0]  b0, b1, b2, b3;
  logic signed [15:0] p0, p1, p2, p3;
  logic signed [31:0] dot_result;

  assign a0 = a[7:0];   assign a1 = a[15:8];
  assign a2 = a[23:16]; assign a3 = a[31:24];
  assign b0 = b[7:0];   assign b1 = b[15:8];
  assign b2 = b[23:16]; assign b3 = b[31:24];

  assign p0 = a0 * b0;
  assign p1 = a1 * b1;
  assign p2 = a2 * b2;
  assign p3 = a3 * b3;
  assign dot_result = {{16{p0[15]}}, p0} + {{16{p1[15]}}, p1}
                    + {{16{p2[15]}}, p2} + {{16{p3[15]}}, p3};

  // ---- MUL / SQUARE internals ----
  // XRyan keeps only the low 32 result bits, matching the existing ISA spec.
  /* verilator lint_off UNUSEDSIGNAL */
  logic signed [63:0] mul_full;
  logic signed [63:0] sqr_full;
  /* verilator lint_on UNUSEDSIGNAL */
  assign mul_full = a * b;                // signed 32×32 → 64
  assign sqr_full = a * a;               // same hardware, different routing

  // ---- Main ALU ----
  always_comb begin
    unique case (alu_op)
      ALU_ADD : result = ua + ub;
      ALU_SUB : result = ua - ub;
      ALU_AND : result = a & b;
      ALU_OR  : result = a | b;
      ALU_XOR : result = a ^ b;
      ALU_SLL : result = ua << b[4:0];
      ALU_SRL : result = ua >> b[4:0];
      ALU_SRA : result = $unsigned(a >>> b[4:0]);
      ALU_SLT : result = {31'd0, (a < b)};           // signed comparison
      ALU_SLTU: result = {31'd0, (ua < ub)};          // unsigned comparison

      // ---- XRyan ----
      ALU_MAX : result = (a > b) ? $unsigned(a) : $unsigned(b);
      ALU_MIN : result = (a < b) ? $unsigned(a) : $unsigned(b);
      ALU_MUL : result = mul_full[31:0];
      ALU_SQR : result = sqr_full[31:0];
      ALU_DOT : result = $unsigned(dot_result);

      ALU_DIV : result = 32'd0;  // placeholder; handled by div_unit
      default : result = 32'd0;
    endcase
  end

  assign zero = (result == 32'd0);

endmodule
