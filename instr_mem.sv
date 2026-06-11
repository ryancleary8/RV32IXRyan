/*
 * Ryan_ISA
 * File: instr_mem.sv
 * Author: Ryan Cleary
 * Copyright (c) 2026 Ryan Cleary
 * License: MIT; see LICENSE.
 *
 * Purpose:
 *   Load and serve simulation instructions from a hex-backed instruction memory.
 */

// =============================================================================
// instr_mem.sv — Instruction memory (ROM) for RV32IXRyan
// =============================================================================
// 16 KiB default.  Word-addressed, asynchronous read.
// Initialised from a hex file at simulation time.
// =============================================================================

module instr_mem #(
    parameter int DEPTH   = 4096,               // words (16 KiB)
    parameter     HEX_FILE = "program.hex"
) (
    input  logic [31:0] addr,
    output logic [31:0] instr
);

  logic [31:0] mem [0:DEPTH-1];
  localparam int INDEX_BITS = $clog2(DEPTH);
  logic [INDEX_BITS-1:0] word_index;

  assign word_index = addr[INDEX_BITS+1:2];

  // Instruction memory is word-aligned and 16 KiB by default; higher address
  // bits and the byte offset bits are intentionally ignored.
  /* verilator lint_off UNUSEDSIGNAL */
  logic [31-INDEX_BITS:0] unused_addr_bits;
  assign unused_addr_bits = {addr[31:INDEX_BITS+2], addr[1:0]};
  /* verilator lint_on UNUSEDSIGNAL */

  initial begin
    $readmemh(HEX_FILE, mem);
  end

  // Word-aligned read (ignore bottom 2 bits)
  assign instr = mem[word_index];

endmodule
