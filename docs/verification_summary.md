<!--
Ryan_ISA
File: docs/verification_summary.md
Author: Ryan Cleary
Copyright (c) 2026 Ryan Cleary
License: MIT; see LICENSE.

Purpose:
  Summarize the verified toolchain, RTL checks, expected commands, and evidence logs.
-->

# RV32IXRyan Verification Summary

Prepared for the class-ready deliverable pass.

## What Is Verified

- Python assembler, disassembler, emulator, and binary-generation helpers are covered by `tests/test_tools.py`.
- `asm/programs/example_xryan.s` regenerates `program.hex` and `program.lst`.
- The example emulator trace reaches `ebreak` and confirms the XRyan DOT result is `70` in `x10`.
- Verilator lint runs over the RTL source files with the package/constants used by the design.
- RTL testbenches cover ALU base operations, XRyan `MAX`, `MIN`, `MUL`, `SQUARE`, `DOT`, and divider edge cases.

## Expected Commands

```bash
scripts/build_example.sh
scripts/run_tool_tests.sh
scripts/run_lint.sh
scripts/run_rtl_tests.sh
scripts/run_all.sh
```

`program.hex` is a one-word-per-line `$readmemh` file suitable for `instr_mem.sv`.

## Intentional Limitations

- SYSTEM instructions are NOP-like in the RTL.
- The Python emulator treats `ecall` and `ebreak` as halt markers by default for convenient program termination.
- Trap handling, CSR support, privilege modes, interrupts, and exceptions are outside this project scope.
- The current RTL tests are directed checks, not randomized or lockstep CPU-level verification.
