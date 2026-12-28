/*
 * Ryan_ISA
 * File: tb/tb_cpu_top.sv
 * Author: Ryan Cleary
 * Copyright (c) 2026 Ryan Cleary
 * License: MIT; see LICENSE.
 *
 * Purpose:
 *   Run a smoke program through the integrated CPU top-level design.
 */

`timescale 1ns/1ps

module tb_cpu_top;
  logic clk;
  logic rst_n;
  int failures;
  int cycles;

  cpu_top #(
    .IMEM_HEX_FILE("logs/cpu_smoke.hex")
  ) dut (
    .clk(clk),
    .rst_n(rst_n)
  );

  initial forever #5 clk = ~clk;

  task automatic check_reg(input string name, input int reg_idx, input logic [31:0] expected);
    logic [31:0] got;
    begin
      got = dut.rf.regs[reg_idx];
      if (got !== expected) begin
        $display("FAIL tb_cpu_top %s: x%0d expected 0x%08h got 0x%08h", name, reg_idx, expected, got);
        failures++;
      end else begin
        $display("PASS tb_cpu_top %s: x%0d = 0x%08h", name, reg_idx, got);
      end
    end
  endtask

  task automatic check_mem_byte(input string name, input int byte_addr, input logic [7:0] expected);
    logic [7:0] got;
    begin
      got = dut.dmem.mem[byte_addr];
      if (got !== expected) begin
        $display("FAIL tb_cpu_top %s: mem[%0d] expected 0x%02h got 0x%02h", name, byte_addr, expected, got);
        failures++;
      end else begin
        $display("PASS tb_cpu_top %s: mem[%0d] = 0x%02h", name, byte_addr, got);
      end
    end
  endtask

  initial begin
    clk = 1'b0;
    rst_n = 1'b0;
    failures = 0;
    cycles = 0;

    repeat (2) @(posedge clk);
    rst_n = 1'b1;

    while (cycles < 200) begin
      @(posedge clk);
      #1;
      cycles++;
      if (dut.rf.regs[19] === 32'd99) break;
    end

    if (dut.rf.regs[19] !== 32'd99) begin
      $display("FAIL tb_cpu_top: program did not reach done marker within %0d cycles", cycles);
      failures++;
    end else begin
      $display("PASS tb_cpu_top reached done marker in %0d cycles", cycles);
    end

    check_reg("li_x1", 1, 32'd10);
    check_reg("li_x2", 2, 32'd3);
    check_reg("add", 3, 32'd13);
    check_reg("sub", 4, 32'd7);
    check_reg("lw_after_sw", 5, 32'd13);
    check_reg("lb_positive", 6, 32'd7);
    check_reg("li_negative", 7, 32'hffff_ffff);
    check_reg("lb_negative", 8, 32'hffff_ffff);
    check_reg("lbu", 9, 32'd255);
    check_reg("xryan_max", 10, 32'd13);
    check_reg("xryan_min", 11, 32'd7);
    check_reg("xryan_mul", 12, 32'd21);
    check_reg("xryan_square", 13, 32'd9);
    check_reg("dot_operand_a", 14, 32'h0403_0201);
    check_reg("dot_operand_b", 15, 32'h0807_0605);
    check_reg("xryan_dot", 16, 32'd70);
    check_reg("xryan_div", 17, 32'd7);
    check_reg("branch_skipped_overwrite", 18, 32'd55);
    check_reg("done_marker", 19, 32'd99);

    check_mem_byte("sw_byte0", 0, 8'h0d);
    check_mem_byte("sw_byte1", 1, 8'h00);
    check_mem_byte("sw_byte2", 2, 8'h00);
    check_mem_byte("sw_byte3", 3, 8'h00);
    check_mem_byte("sb_positive", 4, 8'h07);
    check_mem_byte("sb_negative", 5, 8'hff);

    if (failures == 0) begin
      $display("PASS tb_cpu_top all checks");
      $finish;
    end else begin
      $display("FAIL tb_cpu_top %0d failure(s)", failures);
      $fatal(1);
    end
  end
endmodule
