/*
 * Ryan_ISA
 * File: tb/tb_instr_mem.sv
 * Author: Ryan Cleary
 * Copyright (c) 2026 Ryan Cleary
 * License: MIT; see LICENSE.
 *
 * Purpose:
 *   Verify instruction memory reads against a small test hex file.
 */

`timescale 1ns/1ps

module tb_instr_mem;
  logic [31:0] addr;
  logic [31:0] instr;
  int failures;

  instr_mem #(
    .DEPTH(4),
    .HEX_FILE("tb/instr_mem_test.hex")
  ) dut (
    .addr(addr),
    .instr(instr)
  );

  task automatic check(input string name, input logic [31:0] a, input logic [31:0] expected);
    begin
      addr = a;
      #1;
      if (instr !== expected) begin
        $display("FAIL tb_instr_mem %s: expected 0x%08h got 0x%08h", name, expected, instr);
        failures++;
      end else begin
        $display("PASS tb_instr_mem %s: 0x%08h", name, instr);
      end
    end
  endtask

  initial begin
    failures = 0;
    check("word0", 32'd0, 32'h1111_1111);
    check("word1", 32'd4, 32'h2222_2222);
    check("word2", 32'd8, 32'h3333_3333);
    check("word3", 32'd12, 32'h4444_4444);
    check("byte_offset_ignored", 32'd6, 32'h2222_2222);
    check("higher_bits_ignored_by_depth_index", 32'd16, 32'h1111_1111);

    if (failures == 0) begin
      $display("PASS tb_instr_mem all checks");
      $finish;
    end else begin
      $display("FAIL tb_instr_mem %0d failure(s)", failures);
      $fatal(1);
    end
  end
endmodule
