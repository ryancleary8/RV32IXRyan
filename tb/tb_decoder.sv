/*
 * Ryan_ISA
 * File: tb/tb_decoder.sv
 * Author: Ryan Cleary
 * Copyright (c) 2026 Ryan Cleary
 * License: MIT; see LICENSE.
 *
 * Purpose:
 *   Verify decode outputs for representative RV32I and XRyan instructions.
 */

`timescale 1ns/1ps

import rv32i_xryan_pkg::*;

module tb_decoder;
  logic [31:0] instr;
  logic [4:0] rs1;
  logic [4:0] rs2;
  logic [4:0] rd;
  logic reg_we;
  logic [31:0] imm;
  alu_op_t alu_op;
  logic alu_src_b;
  logic is_multicycle;
  logic mem_we;
  logic mem_re;
  logic [1:0] mem_width;
  logic mem_sign;
  wb_src_t wb_src;
  logic is_branch;
  logic is_jal;
  logic is_jalr;
  logic [2:0] branch_op;
  logic illegal_instr;
  int failures;

  decoder dut (
    .instr(instr),
    .rs1(rs1),
    .rs2(rs2),
    .rd(rd),
    .reg_we(reg_we),
    .imm(imm),
    .alu_op(alu_op),
    .alu_src_b(alu_src_b),
    .is_multicycle(is_multicycle),
    .mem_we(mem_we),
    .mem_re(mem_re),
    .mem_width(mem_width),
    .mem_sign(mem_sign),
    .wb_src(wb_src),
    .is_branch(is_branch),
    .is_jal(is_jal),
    .is_jalr(is_jalr),
    .branch_op(branch_op),
    .illegal_instr(illegal_instr)
  );

  function automatic logic [31:0] enc_r(
    input logic [6:0] f7,
    input logic [4:0] in_rs2,
    input logic [4:0] in_rs1,
    input logic [2:0] f3,
    input logic [4:0] in_rd,
    input logic [6:0] op
  );
    enc_r = {f7, in_rs2, in_rs1, f3, in_rd, op};
  endfunction

  function automatic logic [31:0] enc_i(
    input logic [11:0] in_imm,
    input logic [4:0] in_rs1,
    input logic [2:0] f3,
    input logic [4:0] in_rd,
    input logic [6:0] op
  );
    enc_i = {in_imm, in_rs1, f3, in_rd, op};
  endfunction

  function automatic logic [31:0] enc_s(
    input logic [11:0] in_imm,
    input logic [4:0] in_rs2,
    input logic [4:0] in_rs1,
    input logic [2:0] f3
  );
    enc_s = {in_imm[11:5], in_rs2, in_rs1, f3, in_imm[4:0], OP_STORE};
  endfunction

  function automatic logic [31:0] enc_b(
    input logic [12:0] in_imm,
    input logic [4:0] in_rs2,
    input logic [4:0] in_rs1,
    input logic [2:0] f3
  );
    enc_b = {
      in_imm[12],
      in_imm[10:5],
      in_rs2,
      in_rs1,
      f3,
      in_imm[4:1],
      in_imm[11],
      OP_BRANCH
    };
  endfunction

  function automatic logic [31:0] enc_u(
    input logic [19:0] in_imm,
    input logic [4:0] in_rd,
    input logic [6:0] op
  );
    enc_u = {in_imm, in_rd, op};
  endfunction

  function automatic logic [31:0] enc_j(input logic [20:0] in_imm, input logic [4:0] in_rd);
    enc_j = {in_imm[20], in_imm[10:1], in_imm[11], in_imm[19:12], in_rd, OP_JAL};
  endfunction

  task automatic fail(input string name, input string field);
    begin
      $display("FAIL tb_decoder %s: %s", name, field);
      failures++;
    end
  endtask

  task automatic check_common(
    input string name,
    input logic [4:0] exp_rd,
    input logic [4:0] exp_rs1,
    input logic [4:0] exp_rs2,
    input logic exp_reg_we,
    input alu_op_t exp_alu,
    input logic exp_alu_src_b,
    input wb_src_t exp_wb,
    input logic exp_illegal
  );
    begin
      #1;
      if (rd !== exp_rd) fail(name, "rd");
      if (rs1 !== exp_rs1) fail(name, "rs1");
      if (rs2 !== exp_rs2) fail(name, "rs2");
      if (reg_we !== exp_reg_we) fail(name, "reg_we");
      if (alu_op !== exp_alu) fail(name, "alu_op");
      if (alu_src_b !== exp_alu_src_b) fail(name, "alu_src_b");
      if (wb_src !== exp_wb) fail(name, "wb_src");
      if (illegal_instr !== exp_illegal) fail(name, "illegal_instr");
      if (failures == 0) $display("PASS tb_decoder %s", name);
    end
  endtask

  initial begin
    failures = 0;

    instr = enc_r(7'b0000000, 5'd2, 5'd1, 3'b000, 5'd3, OP_REG);
    check_common("add", 5'd3, 5'd1, 5'd2, 1'b1, ALU_ADD, 1'b0, WB_ALU, 1'b0);

    instr = enc_r(7'b0100000, 5'd2, 5'd1, 3'b000, 5'd4, OP_REG);
    check_common("sub", 5'd4, 5'd1, 5'd2, 1'b1, ALU_SUB, 1'b0, WB_ALU, 1'b0);

    instr = enc_i(12'hffb, 5'd1, 3'b000, 5'd5, OP_IMM);
    check_common("addi_negative", 5'd5, 5'd1, 5'd27, 1'b1, ALU_ADD, 1'b1, WB_ALU, 1'b0);
    if (imm !== 32'hffff_fffb) fail("addi_negative", "imm");

    instr = enc_i(12'd8, 5'd1, 3'b010, 5'd6, OP_LOAD);
    check_common("lw", 5'd6, 5'd1, 5'd8, 1'b1, ALU_ADD, 1'b1, WB_MEM, 1'b0);
    if (!mem_re || mem_we || mem_width !== 2'b10 || mem_sign !== 1'b0) fail("lw", "memory controls");

    instr = enc_i(12'd9, 5'd1, 3'b100, 5'd7, OP_LOAD);
    check_common("lbu", 5'd7, 5'd1, 5'd9, 1'b1, ALU_ADD, 1'b1, WB_MEM, 1'b0);
    if (!mem_re || mem_we || mem_width !== 2'b00 || mem_sign !== 1'b1) fail("lbu", "memory controls");

    instr = enc_s(12'hffc, 5'd6, 5'd1, 3'b010);
    check_common("sw_negative_offset", 5'd28, 5'd1, 5'd6, 1'b0, ALU_ADD, 1'b1, WB_ALU, 1'b0);
    if (imm !== 32'hffff_fffc || !mem_we || mem_re || mem_width !== 2'b10) fail("sw_negative_offset", "store controls");

    instr = enc_b(13'd8, 5'd2, 5'd1, BEQ);
    check_common("beq", 5'd8, 5'd1, 5'd2, 1'b0, ALU_SUB, 1'b0, WB_ALU, 1'b0);
    if (!is_branch || branch_op !== BEQ || imm !== 32'd8) fail("beq", "branch controls");

    instr = enc_j(21'd16, 5'd1);
    check_common("jal", 5'd1, 5'd0, 5'd16, 1'b1, ALU_ADD, 1'b0, WB_PC4, 1'b0);
    if (!is_jal || imm !== 32'd16) fail("jal", "jump controls");

    instr = enc_i(12'd12, 5'd1, 3'b000, 5'd5, OP_JALR);
    check_common("jalr", 5'd5, 5'd1, 5'd12, 1'b1, ALU_ADD, 1'b0, WB_PC4, 1'b0);
    if (!is_jalr || imm !== 32'd12) fail("jalr", "jump controls");

    instr = enc_u(20'h12345, 5'd9, OP_LUI);
    check_common("lui", 5'd9, 5'd8, 5'd3, 1'b1, ALU_ADD, 1'b0, WB_IMM, 1'b0);
    if (imm !== 32'h1234_5000) fail("lui", "imm");

    instr = enc_r(XRYAN_F7, 5'd2, 5'd1, F3_MAX, 5'd10, OP_CUSTOM0);
    check_common("xryan_max", 5'd10, 5'd1, 5'd2, 1'b1, ALU_MAX, 1'b0, WB_ALU, 1'b0);

    instr = enc_r(XRYAN_F7, 5'd0, 5'd1, F3_SQUARE, 5'd11, OP_CUSTOM0);
    check_common("xryan_square", 5'd11, 5'd1, 5'd0, 1'b1, ALU_SQR, 1'b0, WB_ALU, 1'b0);

    instr = enc_r(XRYAN_F7, 5'd2, 5'd1, F3_DOT, 5'd12, OP_CUSTOM0);
    check_common("xryan_dot", 5'd12, 5'd1, 5'd2, 1'b1, ALU_DOT, 1'b0, WB_ALU, 1'b0);

    instr = enc_r(XRYAN_F7, 5'd2, 5'd1, F3_DIV, 5'd13, OP_CUSTOM1);
    check_common("xryan_div", 5'd13, 5'd1, 5'd2, 1'b1, ALU_DIV, 1'b0, WB_ALU, 1'b0);
    if (!is_multicycle) fail("xryan_div", "is_multicycle");

    instr = enc_r(7'b0000000, 5'd2, 5'd1, F3_MAX, 5'd14, OP_CUSTOM0);
    check_common("illegal_custom_marker", 5'd14, 5'd1, 5'd2, 1'b0, ALU_ADD, 1'b0, WB_ALU, 1'b1);

    if (failures == 0) begin
      $display("PASS tb_decoder all checks");
      $finish;
    end else begin
      $display("FAIL tb_decoder %0d failure(s)", failures);
      $fatal(1);
    end
  end
endmodule
