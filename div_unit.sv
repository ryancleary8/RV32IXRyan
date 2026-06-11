/*
 * Ryan_ISA
 * File: div_unit.sv
 * Author: Ryan Cleary
 * Copyright (c) 2026 Ryan Cleary
 * License: MIT; see LICENSE.
 *
 * Purpose:
 *   Implement the signed multicycle divider used by the XRyan DIV instruction.
 */

// =============================================================================
// div_unit.sv — 32-bit signed restoring divider for XRyan DIV instruction
// =============================================================================
// Algorithm : non-restoring shift-subtract (one bit per cycle → 32 cycles).
// Interface :
//   • start  : pulse high for 1 cycle to begin a new division
//   • done   : asserts high when quotient is valid
//   • result : signed quotient (rd = rs1 / rs2)
//
// Edge cases:
//   • Divide by zero → result = 32'hFFFF_FFFF (all-ones), done asserts
//   • INT_MIN / -1   → result = INT_MIN (overflow, matches RISC-V M-ext)
// =============================================================================

module div_unit (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        start,
    input  logic [31:0] dividend,   // rs1
    input  logic [31:0] divisor,    // rs2
    output logic [31:0] result,     // quotient
    output logic        done,
    output logic        div_by_zero
);

  // ---- State machine ----
  typedef enum logic [1:0] {
    IDLE    = 2'd0,
    COMPUTE = 2'd1,
    FINISH  = 2'd2
  } state_t;

  state_t state;

  // ---- Internal registers ----
  logic [5:0]  count;           // counts 0..31
  logic [31:0] partial;         // partial remainder
  logic [31:0] quot;
  logic        result_negative;

  // Absolute values for unsigned core
  logic [31:0] abs_dividend, abs_divisor;

  always_comb begin
    abs_dividend = (dividend[31]) ? (~dividend + 32'd1) : dividend;
    abs_divisor  = (divisor[31])  ? (~divisor  + 32'd1) : divisor;
  end

  // ---- Sequential division ----
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state           <= IDLE;
      done            <= 1'b0;
      div_by_zero     <= 1'b0;
      result          <= 32'd0;
      count           <= 6'd0;
      partial         <= 32'd0;
      quot            <= 32'd0;
      result_negative <= 1'b0;
    end else begin
      done <= 1'b0;  // default

      unique case (state)

        IDLE: begin
          if (start) begin
            if (divisor == 32'd0) begin
              // Divide-by-zero: return all-ones
              result      <= 32'hFFFF_FFFF;
              div_by_zero <= 1'b1;
              done        <= 1'b1;
              state       <= IDLE;
            end else if (dividend == 32'h8000_0000 && divisor == 32'hFFFF_FFFF) begin
              // Overflow: INT_MIN / -1
              result      <= 32'h8000_0000;
              div_by_zero <= 1'b0;
              done        <= 1'b1;
              state       <= IDLE;
            end else begin
              div_by_zero     <= 1'b0;
              result_negative <= dividend[31] ^ divisor[31];
              partial         <= 32'd0;
              quot            <= abs_dividend;
              count           <= 6'd0;
              state           <= COMPUTE;
            end
          end
        end

        COMPUTE: begin
          // Shift partial remainder left, bring in next bit of dividend
          logic [32:0] shifted;
          logic [32:0] subtracted;
          shifted    = {partial, quot[31]};
          subtracted = shifted - {1'b0, abs_divisor};

          if (!subtracted[32]) begin
            // Subtraction didn't borrow → quotient bit = 1
            partial <= subtracted[31:0];
            quot    <= {quot[30:0], 1'b1};
          end else begin
            // Subtraction borrowed → quotient bit = 0
            partial <= shifted[31:0];
            quot    <= {quot[30:0], 1'b0};
          end

          if (count == 6'd31) begin
            state <= FINISH;
          end else begin
            count <= count + 6'd1;
          end
        end

        FINISH: begin
          // Apply sign
          result <= result_negative ? (~quot + 32'd1) : quot;
          done   <= 1'b1;
          state  <= IDLE;
        end

        default: state <= IDLE;

      endcase
    end
  end

endmodule
