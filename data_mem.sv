/*
 * Ryan_ISA
 * File: data_mem.sv
 * Author: Ryan Cleary
 * Copyright (c) 2026 Ryan Cleary
 * License: MIT; see LICENSE.
 *
 * Purpose:
 *   Provide byte-addressable data memory with byte, half-word, and word accesses.
 */

// =============================================================================
// data_mem.sv — Byte-addressable data memory for RV32IXRyan
// =============================================================================
// 64 KiB default size.  Supports byte, half-word, and word accesses.
// Synchronous write, combinational read for the single-cycle CPU load path.
// =============================================================================

module data_mem #(
    parameter int DEPTH = 65536    // bytes
) (
    input  logic        clk,
    input  logic        we,
    input  logic        re,
    input  logic [31:0] addr,
    input  logic [31:0] wdata,
    input  logic [1:0]  width,     // 00=byte, 01=half, 10=word
    input  logic        sign_ext,  // 1 = zero-extend, 0 = sign-extend
    output logic [31:0] rdata
);

  logic [7:0] mem [0:DEPTH-1];

  // ---- Write ----
  always_ff @(posedge clk) begin
    if (we) begin
      unique case (width)
        2'b00: mem[addr]             <= wdata[7:0];
        2'b01: begin
               mem[addr]             <= wdata[7:0];
               mem[addr + 32'd1]     <= wdata[15:8];
               end
        2'b10: begin
               mem[addr]             <= wdata[7:0];
               mem[addr + 32'd1]     <= wdata[15:8];
               mem[addr + 32'd2]     <= wdata[23:16];
               mem[addr + 32'd3]     <= wdata[31:24];
               end
        default: ;
      endcase
    end
  end

  // ---- Read ----
  always_comb begin
    if (re) begin
      unique case (width)
        2'b00: rdata = sign_ext
                        ? {24'd0,           mem[addr]}
                        : {{24{mem[addr][7]}}, mem[addr]};
        2'b01: rdata = sign_ext
                        ? {16'd0,           mem[addr+1], mem[addr]}
                        : {{16{mem[addr+1][7]}}, mem[addr+1], mem[addr]};
        2'b10: rdata = {mem[addr+3], mem[addr+2], mem[addr+1], mem[addr]};
        default: rdata = 32'd0;
      endcase
    end else begin
      rdata = 32'd0;
    end
  end

endmodule
