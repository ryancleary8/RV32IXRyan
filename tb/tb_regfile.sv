/*
 * Ryan_ISA
 * File: tb/tb_regfile.sv
 * Author: Ryan Cleary
 * Copyright (c) 2026 Ryan Cleary
 * License: MIT; see LICENSE.
 *
 * Purpose:
 *   Verify register writes, reads, and x0 hardwired-zero behavior.
 */

`timescale 1ns/1ps

module tb_regfile;
  logic clk;
  logic we;
  logic [4:0] rs1;
  logic [4:0] rs2;
  logic [4:0] rd;
  logic [31:0] wd;
  logic [31:0] rd1;
  logic [31:0] rd2;
  int failures;

  regfile dut (
    .clk(clk),
    .we(we),
    .rs1(rs1),
    .rs2(rs2),
    .rd(rd),
    .wd(wd),
    .rd1(rd1),
    .rd2(rd2)
  );

  initial forever #5 clk = ~clk;

  task automatic check(input string name, input logic [31:0] got, input logic [31:0] expected);
    if (got !== expected) begin
      $display("FAIL tb_regfile %s: expected 0x%08h got 0x%08h", name, expected, got);
      failures++;
    end else begin
      $display("PASS tb_regfile %s: 0x%08h", name, got);
    end
  endtask

  initial begin
    clk = 1'b0;
    failures = 0;
    we = 1'b0;
    rs1 = 5'd0;
    rs2 = 5'd0;
    rd = 5'd0;
    wd = 32'd0;
    #1;
    check("x0_read_port_1", rd1, 32'd0);
    check("x0_read_port_2", rd2, 32'd0);

    rd = 5'd5;
    wd = 32'h1234_5678;
    we = 1'b1;
    @(posedge clk);
    #1;
    we = 1'b0;
    rs1 = 5'd5;
    rs2 = 5'd0;
    #1;
    check("write_then_async_read_x5", rd1, 32'h1234_5678);
    check("x0_still_zero", rd2, 32'd0);

    rd = 5'd0;
    wd = 32'hffff_ffff;
    we = 1'b1;
    @(posedge clk);
    #1;
    we = 1'b0;
    rs1 = 5'd0;
    #1;
    check("x0_write_ignored", rd1, 32'd0);

    rd = 5'd6;
    wd = 32'hfeed_beef;
    we = 1'b1;
    rs1 = 5'd5;
    rs2 = 5'd6;
    @(posedge clk);
    #1;
    we = 1'b0;
    check("existing_read_port", rd1, 32'h1234_5678);
    check("new_read_port", rd2, 32'hfeed_beef);

    if (failures == 0) begin
      $display("PASS tb_regfile all checks");
      $finish;
    end else begin
      $display("FAIL tb_regfile %0d failure(s)", failures);
      $fatal(1);
    end
  end
endmodule
