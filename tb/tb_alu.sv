/*
 * Ryan_ISA
 * File: tb/tb_alu.sv
 * Author: Ryan Cleary
 * Copyright (c) 2026 Ryan Cleary
 * License: MIT; see LICENSE.
 *
 * Purpose:
 *   Verify RV32I and XRyan ALU operations against expected results.
 */

`timescale 1ns/1ps

import rv32i_xryan_pkg::*;

module tb_alu;
  logic signed [31:0] a;
  logic signed [31:0] b;
  alu_op_t alu_op;
  logic [31:0] result;
  logic zero;
  int failures;

  alu dut (
    .a(a),
    .b(b),
    .alu_op(alu_op),
    .result(result),
    .zero(zero)
  );

  task automatic check(input string name, input logic [31:0] expected);
    #1;
    if (result !== expected) begin
      $display("FAIL tb_alu %s: expected 0x%08h got 0x%08h", name, expected, result);
      failures++;
    end else begin
      $display("PASS tb_alu %s: 0x%08h", name, result);
    end
  endtask

  initial begin
    failures = 0;

    a = 32'd12; b = 32'd30; alu_op = ALU_ADD; check("add", 32'd42);
    a = 32'd12; b = 32'd30; alu_op = ALU_SUB; check("sub", 32'hffff_ffee);
    a = 32'hff00_ff00; b = 32'h0f0f_0f0f; alu_op = ALU_AND; check("and", 32'h0f00_0f00);
    a = 32'hff00_ff00; b = 32'h0f0f_0f0f; alu_op = ALU_OR; check("or", 32'hff0f_ff0f);
    a = 32'hff00_ff00; b = 32'h0f0f_0f0f; alu_op = ALU_XOR; check("xor", 32'hf00f_f00f);
    a = 32'h0000_0003; b = 32'd4; alu_op = ALU_SLL; check("sll", 32'h0000_0030);
    a = 32'h8000_0000; b = 32'd4; alu_op = ALU_SRL; check("srl", 32'h0800_0000);
    a = 32'h8000_0000; b = 32'd4; alu_op = ALU_SRA; check("sra", 32'hf800_0000);
    a = -32'sd2; b = 32'sd1; alu_op = ALU_SLT; check("slt_signed", 32'd1);
    a = 32'hffff_fffe; b = 32'd1; alu_op = ALU_SLTU; check("sltu_unsigned", 32'd0);

    a = 32'sd10; b = -32'sd5; alu_op = ALU_MAX; check("xryan_max_signed", 32'd10);
    a = 32'sd10; b = -32'sd5; alu_op = ALU_MIN; check("xryan_min_signed", 32'hffff_fffb);
    a = -32'sd5; b = -32'sd5; alu_op = ALU_MUL; check("xryan_mul_low32", 32'd25);
    a = -32'sd5; b = 32'd0; alu_op = ALU_SQR; check("xryan_square_low32", 32'd25);

    // a lanes = [-128, -1, 2, 1], b lanes = [2, 1, 1, 2], dot = -253.
    a = 32'h0102_ff80; b = 32'h0201_0102; alu_op = ALU_DOT;
    check("xryan_dot_signed_lanes", 32'hffff_ff03);

    a = 32'd0; b = 32'd0; alu_op = ALU_ADD; check("zero_flag_data", 32'd0);
    if (zero !== 1'b1) begin
      $display("FAIL tb_alu zero flag not asserted");
      failures++;
    end

    if (failures == 0) begin
      $display("PASS tb_alu all checks");
      $finish;
    end else begin
      $display("FAIL tb_alu %0d failure(s)", failures);
      $fatal(1);
    end
  end
endmodule
