/*
 * Ryan_ISA
 * File: regfile.sv
 * Author: Ryan Cleary
 * Copyright (c) 2026 Ryan Cleary
 * License: MIT; see LICENSE.
 *
 * Purpose:
 *   Implement the RV32I 32-register file with hardwired x0 semantics.
 */

// =============================================================================
// regfile.sv — 32×32 RISC-V register file
// =============================================================================
// • x0 is hardwired to zero (writes are silently discarded).
// • Synchronous write, asynchronous (combinational) read — typical for
//   single-cycle or pipelined designs.
// =============================================================================

module regfile (
    input  logic        clk,
    input  logic        we,          // write enable
    input  logic [4:0]  rs1,         // read address 1
    input  logic [4:0]  rs2,         // read address 2
    input  logic [4:0]  rd,          // write address
    input  logic [31:0] wd,          // write data
    output logic [31:0] rd1,         // read data 1
    output logic [31:0] rd2          // read data 2
);

  logic [31:0] regs [1:31];          // x1..x31; x0 is implicit zero

  // Synchronous write
  always_ff @(posedge clk) begin
    if (we && rd != 5'd0)
      regs[rd] <= wd;
  end

  // Asynchronous read (x0 always returns 0)
  assign rd1 = (rs1 == 5'd0) ? 32'd0 : regs[rs1];
  assign rd2 = (rs2 == 5'd0) ? 32'd0 : regs[rs2];

endmodule
