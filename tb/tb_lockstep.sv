/*
 * Ryan_ISA
 * File: tb/tb_lockstep.sv
 * Author: Ryan Cleary
 * Copyright (c) 2026 Ryan Cleary
 * License: MIT; see LICENSE.
 *
 * Purpose:
 *   Run logs/random_program.hex and print one line per completed instruction.
 *   scripts/run_random_tests.py compares the lines with the Python emulator.
 */

`timescale 1ns/1ps

module tb_lockstep;
  localparam logic [31:0] EBREAK = 32'h0010_0073;
  localparam int MAX_CYCLES = 200000;

  logic clk;
  logic rst_n;

  cpu_top #(
    .IMEM_HEX_FILE("logs/random_program.hex")
  ) dut (
    .clk(clk),
    .rst_n(rst_n)
  );

  initial forever #5 clk = ~clk;

  initial begin
    clk = 1'b0;
    rst_n = 1'b0;
    // Match the emulator, which starts with cleared registers and memory.
    for (int i = 1; i < 32; i++) dut.rf.regs[i] = 32'd0;
    for (int i = 0; i < 65536; i++) dut.dmem.mem[i] = 8'd0;
    repeat (2) @(negedge clk);
    rst_n = 1'b1;

    // Sample on the falling edge, when this cycle's writeback is settled.
    for (int cycle = 0; cycle < MAX_CYCLES; cycle++) begin
      #1;
      if (!dut.stall) begin
        $display("STEP %08h %08h %0d %0d %08h %08h %0d",
                 dut.pc, dut.instr, dut.reg_we_gated, dut.rd_addr,
                 dut.wb_data, dut.pc_next, dut.illegal_instr_dec);
        if (dut.instr == EBREAK) $finish;
      end
      @(negedge clk);
    end
    $display("FAIL tb_lockstep: no ebreak within %0d cycles", MAX_CYCLES);
    $fatal(1);
  end
endmodule
