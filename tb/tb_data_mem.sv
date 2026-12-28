/*
 * Ryan_ISA
 * File: tb/tb_data_mem.sv
 * Author: Ryan Cleary
 * Copyright (c) 2026 Ryan Cleary
 * License: MIT; see LICENSE.
 *
 * Purpose:
 *   Verify byte, half-word, word, and sign-extension behavior in data memory.
 */

`timescale 1ns/1ps

module tb_data_mem;
  logic clk;
  logic we;
  logic re;
  logic [31:0] addr;
  logic [31:0] wdata;
  logic [1:0] width;
  logic sign_ext;
  logic [31:0] rdata;
  int failures;

  data_mem #(.DEPTH(256)) dut (
    .clk(clk),
    .we(we),
    .re(re),
    .addr(addr),
    .wdata(wdata),
    .width(width),
    .sign_ext(sign_ext),
    .rdata(rdata)
  );

  initial forever #5 clk = ~clk;

  task automatic check(input string name, input logic [31:0] expected);
    #1;
    if (rdata !== expected) begin
      $display("FAIL tb_data_mem %s: expected 0x%08h got 0x%08h", name, expected, rdata);
      failures++;
    end else begin
      $display("PASS tb_data_mem %s: 0x%08h", name, rdata);
    end
  endtask

  task automatic store(input logic [31:0] a, input logic [31:0] d, input logic [1:0] w);
    begin
      addr = a;
      wdata = d;
      width = w;
      we = 1'b1;
      re = 1'b0;
      @(posedge clk);
      #1;
      we = 1'b0;
    end
  endtask

  task automatic load_check(
    input string name,
    input logic [31:0] a,
    input logic [1:0] w,
    input logic unsigned_load,
    input logic [31:0] expected
  );
    begin
      addr = a;
      width = w;
      sign_ext = unsigned_load;
      re = 1'b1;
      we = 1'b0;
      check(name, expected);
      re = 1'b0;
      check({name, "_read_disabled"}, 32'd0);
    end
  endtask

  initial begin
    clk = 1'b0;
    failures = 0;
    we = 1'b0;
    re = 1'b0;
    addr = 32'd0;
    wdata = 32'd0;
    width = 2'b10;
    sign_ext = 1'b0;

    store(32'd0, 32'h1234_80ff, 2'b10);
    load_check("lw_little_endian_word", 32'd0, 2'b10, 1'b0, 32'h1234_80ff);
    load_check("lb_signed", 32'd0, 2'b00, 1'b0, 32'hffff_ffff);
    load_check("lbu_zero_extend", 32'd0, 2'b00, 1'b1, 32'h0000_00ff);
    load_check("lh_signed", 32'd0, 2'b01, 1'b0, 32'hffff_80ff);
    load_check("lhu_zero_extend", 32'd0, 2'b01, 1'b1, 32'h0000_80ff);

    store(32'd8, 32'h0000_abcd, 2'b01);
    load_check("sh_then_lh", 32'd8, 2'b01, 1'b1, 32'h0000_abcd);

    store(32'd12, 32'h0000_007f, 2'b00);
    load_check("sb_then_lb", 32'd12, 2'b00, 1'b0, 32'h0000_007f);

    if (failures == 0) begin
      $display("PASS tb_data_mem all checks");
      $finish;
    end else begin
      $display("FAIL tb_data_mem %0d failure(s)", failures);
      $fatal(1);
    end
  end
endmodule
