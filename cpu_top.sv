/*
 * Ryan_ISA
 * File: cpu_top.sv
 * Author: Ryan Cleary
 * Copyright (c) 2026 Ryan Cleary
 * License: MIT; see LICENSE.
 *
 * Purpose:
 *   Connect the RV32IXRyan datapath, control, memories, and multicycle divider.
 */

// =============================================================================
// cpu_top.sv — RV32IXRyan single-cycle CPU top level
// =============================================================================
// Architecture:
//   • Single-cycle for all RV32I and XRyan single-cycle instructions.
//   • Stall (PC freeze + register write inhibit) during 32-cycle DIV.
//   • Separate instruction and data memories (Harvard style for simplicity;
//     can be merged for FPGA via dual-port BRAM).
//
// Signal flow:
//   PC → InstrMem → Decoder → RegFile → ALU/DivUnit → Mux → RegFile WB
//                                 ↑
//                         Branch/Jump logic
// =============================================================================

import rv32i_xryan_pkg::*;

module cpu_top #(
    parameter IMEM_HEX_FILE = "program.hex"
) (
    input  logic        clk,
    input  logic        rst_n
);

  // ========================================================================
  // Program Counter
  // ========================================================================
  logic [31:0] pc, pc_next, pc_plus4;
  logic        stall;             // asserted while DIV is running

  assign pc_plus4 = pc + 32'd4;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n)       pc <= 32'd0;
    else if (!stall)  pc <= pc_next;
  end

  // ========================================================================
  // Instruction Fetch
  // ========================================================================
  logic [31:0] instr;
  instr_mem #(
    .HEX_FILE(IMEM_HEX_FILE)
  ) imem (
    .addr  (pc),
    .instr (instr)
  );

  // ========================================================================
  // Decode
  // ========================================================================
  logic [4:0]   rs1_addr, rs2_addr, rd_addr;
  logic         reg_we_dec;
  logic [31:0]  imm_dec;
  alu_op_t      alu_op_dec;
  logic         alu_src_b_dec;
  logic         is_multicycle_dec;
  logic         mem_we_dec, mem_re_dec;
  logic [1:0]   mem_width_dec;
  logic         mem_sign_dec;
  wb_src_t      wb_src_dec;
  logic         is_branch_dec, is_jal_dec, is_jalr_dec;
  logic [2:0]   branch_op_dec;
  logic         illegal_instr_dec;

  decoder dec (
    .instr        (instr),
    .rs1          (rs1_addr),
    .rs2          (rs2_addr),
    .rd           (rd_addr),
    .reg_we       (reg_we_dec),
    .imm          (imm_dec),
    .alu_op       (alu_op_dec),
    .alu_src_b    (alu_src_b_dec),
    .is_multicycle(is_multicycle_dec),
    .mem_we       (mem_we_dec),
    .mem_re       (mem_re_dec),
    .mem_width    (mem_width_dec),
    .mem_sign     (mem_sign_dec),
    .wb_src       (wb_src_dec),
    .is_branch    (is_branch_dec),
    .is_jal       (is_jal_dec),
    .is_jalr      (is_jalr_dec),
    .branch_op    (branch_op_dec),
    .illegal_instr(illegal_instr_dec)
  );

  // ========================================================================
  // Register File
  // ========================================================================
  logic [31:0] rs1_data, rs2_data, wb_data;
  logic        reg_we_gated;          // gated off during stall

  assign reg_we_gated = reg_we_dec & ~stall & ~(is_multicycle_dec & ~div_done);

  regfile rf (
    .clk (clk),
    .we  (reg_we_gated),
    .rs1 (rs1_addr),
    .rs2 (rs2_addr),
    .rd  (rd_addr),
    .wd  (wb_data),
    .rd1 (rs1_data),
    .rd2 (rs2_data)
  );

  // ========================================================================
  // ALU operand mux
  // ========================================================================
  logic [31:0] alu_b;
  assign alu_b = alu_src_b_dec ? imm_dec : rs2_data;

  // For AUIPC the A operand should be PC, not rs1
  logic [31:0] alu_a;
  assign alu_a = (instr[6:0] == OP_AUIPC) ? pc : rs1_data;

  // ========================================================================
  // ALU
  // ========================================================================
  logic [31:0] alu_result;
  logic        alu_zero;

  alu main_alu (
    .a      (alu_a),
    .b      (alu_b),
    .alu_op (alu_op_dec),
    .result (alu_result),
    .zero   (alu_zero)
  );

  // ========================================================================
  // DIV Unit
  // ========================================================================
  logic        div_start, div_done, div_by_zero;
  logic [31:0] div_result;
  logic        div_running;

  // Start DIV on the first cycle of the instruction (not while stalling)
  assign div_start = is_multicycle_dec & ~div_running;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n)         div_running <= 1'b0;
    else if (div_start) div_running <= 1'b1;
    else if (div_done)  div_running <= 1'b0;
  end

  assign stall = div_start | (div_running & ~div_done);

  div_unit du (
    .clk        (clk),
    .rst_n      (rst_n),
    .start      (div_start),
    .dividend   (rs1_data),
    .divisor    (rs2_data),
    .result     (div_result),
    .done       (div_done),
    .div_by_zero(div_by_zero)
  );

  // This educational top level exposes no trap/status port. Keep these decoded
  // status bits visible for waveform/debug use while documenting that they do
  // not currently affect control flow.
  /* verilator lint_off UNUSEDSIGNAL */
  logic unused_status_bits;
  assign unused_status_bits = illegal_instr_dec | div_by_zero;
  /* verilator lint_on UNUSEDSIGNAL */

  // ========================================================================
  // Data Memory
  // ========================================================================
  logic [31:0] mem_rdata;

  data_mem dmem (
    .clk      (clk),
    .we       (mem_we_dec & ~stall),
    .re       (mem_re_dec & ~stall),
    .addr     (alu_result),
    .wdata    (rs2_data),
    .width    (mem_width_dec),
    .sign_ext (mem_sign_dec),
    .rdata    (mem_rdata)
  );

  // ========================================================================
  // Write-back mux
  // ========================================================================
  logic [31:0] alu_or_div;
  assign alu_or_div = is_multicycle_dec ? div_result : alu_result;

  always_comb begin
    unique case (wb_src_dec)
      WB_ALU: wb_data = alu_or_div;
      WB_MEM: wb_data = mem_rdata;
      WB_PC4: wb_data = pc_plus4;
      WB_IMM: wb_data = imm_dec;       // LUI
    endcase
  end

  // ========================================================================
  // Branch / Jump logic
  // ========================================================================
  logic        branch_taken;
  logic [31:0] pc_branch, pc_jalr, pc_jal;

  assign pc_branch = pc + imm_dec;
  assign pc_jalr   = (rs1_data + imm_dec) & ~32'd1;  // clear LSB per spec
  assign pc_jal    = pc + imm_dec;

  always_comb begin
    branch_taken = 1'b0;
    if (is_branch_dec) begin
      unique case (branch_op_dec)
        BEQ : branch_taken =  alu_zero;
        BNE : branch_taken = ~alu_zero;
        BLT : branch_taken =  $signed(rs1_data) <  $signed(rs2_data);
        BGE : branch_taken =  $signed(rs1_data) >= $signed(rs2_data);
        BLTU: branch_taken =  rs1_data <  rs2_data;
        BGEU: branch_taken =  rs1_data >= rs2_data;
        default: branch_taken = 1'b0;
      endcase
    end
  end

  always_comb begin
    if      (is_jal_dec)               pc_next = pc_jal;
    else if (is_jalr_dec)              pc_next = pc_jalr;
    else if (branch_taken)             pc_next = pc_branch;
    else                               pc_next = pc_plus4;
  end

endmodule
