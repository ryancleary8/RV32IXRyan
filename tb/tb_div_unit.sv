/*
 * Ryan_ISA
 * File: tb/tb_div_unit.sv
 * Author: Ryan Cleary
 * Copyright (c) 2026 Ryan Cleary
 * License: MIT; see LICENSE.
 *
 * Purpose:
 *   Verify signed division, divide-by-zero, overflow, and sequencing behavior.
 */

`timescale 1ns/1ps

module tb_div_unit;
  logic clk;
  logic rst_n;
  logic start;
  logic [31:0] dividend;
  logic [31:0] divisor;
  logic [31:0] result;
  logic done;
  logic div_by_zero;
  int failures;

  div_unit dut (
    .clk(clk),
    .rst_n(rst_n),
    .start(start),
    .dividend(dividend),
    .divisor(divisor),
    .result(result),
    .done(done),
    .div_by_zero(div_by_zero)
  );

  initial forever #5 clk = ~clk;

  task automatic reset_dut;
    begin
      rst_n = 1'b0;
      start = 1'b0;
      dividend = 32'd0;
      divisor = 32'd0;
      repeat (2) @(posedge clk);
      rst_n = 1'b1;
      @(posedge clk);
    end
  endtask

  task automatic run_case(
    input string name,
    input logic [31:0] in_dividend,
    input logic [31:0] in_divisor,
    input logic [31:0] expected,
    input logic expected_div_by_zero
  );
    int cycles;
    begin
      dividend = in_dividend;
      divisor = in_divisor;
      start = 1'b1;
      @(posedge clk);
      start = 1'b0;

      cycles = 0;
      while (!done && cycles < 80) begin
        @(posedge clk);
        cycles++;
      end

      if (!done) begin
        $display("FAIL tb_div_unit %s: timeout", name);
        failures++;
      end else if (result !== expected || div_by_zero !== expected_div_by_zero) begin
        $display(
          "FAIL tb_div_unit %s: expected result=0x%08h div0=%0b got result=0x%08h div0=%0b",
          name, expected, expected_div_by_zero, result, div_by_zero
        );
        failures++;
      end else begin
        $display("PASS tb_div_unit %s: 0x%08h", name, result);
      end

      @(posedge clk);
    end
  endtask

  initial begin
    clk = 1'b0;
    failures = 0;
    reset_dut();

    run_case("positive_division", 32'd400, 32'd20, 32'd20, 1'b0);
    run_case("negative_division", -32'sd10, 32'd5, 32'hffff_fffe, 1'b0);
    run_case("divide_by_zero", 32'd10, 32'd0, 32'hffff_ffff, 1'b1);
    run_case("int_min_overflow", 32'h8000_0000, 32'hffff_ffff, 32'h8000_0000, 1'b0);

    if (failures == 0) begin
      $display("PASS tb_div_unit all checks");
      $finish;
    end else begin
      $display("FAIL tb_div_unit %0d failure(s)", failures);
      $fatal(1);
    end
  end
endmodule
