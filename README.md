<!--
Ryan_ISA
File: README.md
Author: Ryan Cleary
Copyright (c) 2026 Ryan Cleary
License: MIT; see LICENSE.

Purpose:
  Document project scope, prerequisites, usage, structure, and verification workflow.
-->

# RV32IXRyan — Custom RISC-V Processor

A semester-long educational CPU design project implementing the **RV32I** base ISA
extended with the custom **XRyan** instruction set extension.

---

## Project Overview

| Item | Value |
|------|-------|
| Base ISA | RV32I |
| Extension | XRyan |
| Final ISA Name | RV32IXRyan |
| HDL Language | SystemVerilog |
| Simulation Target | Verilator |
| Hardware Scope | RTL simulation and testbenches; no board synthesis flow included |

---

## Prerequisites

- Python 3
- Verilator
- `make`
- A C++ compiler supported by Verilator

On macOS, installing Verilator through Homebrew normally provides the required
Verilator support files. The RTL test script also checks for the macOS SDK C++
include path when needed.

---

## Clone and Test

From the repository root, run the full reproducible check:

```bash
scripts/run_all.sh
```

That command rebuilds the public example artifacts, runs the Python toolchain
tests, runs Verilator lint, builds/runs the RTL testbenches, and compares the
CPU with the Python emulator on random programs.

---

## Custom Instructions (XRyan Extension)

| Mnemonic | Operation | Cycles |
|----------|-----------|--------|
| `MAX rd, rs1, rs2` | rd = (rs1 > rs2) ? rs1 : rs2 | 1 |
| `MIN rd, rs1, rs2` | rd = (rs1 < rs2) ? rs1 : rs2 | 1 |
| `MUL rd, rs1, rs2` | rd = rs1 × rs2 | 1 |
| `SQUARE rd, rs1` | rd = rs1 × rs1 | 1 |
| `DIV rd, rs1, rs2` | rd = rs1 ÷ rs2 | 35 (2 when dividing by zero) |
| `DOT rd, rs1, rs2` | dot-product of 4×int8 packed vectors | 1 |

The XRyan extension uses RISC-V custom opcode space. `CUSTOM0` is used for the
single-cycle operations `MAX`, `MIN`, `MUL`, `SQUARE`, and `DOT`; `CUSTOM1` is
used for the multi-cycle `DIV` instruction. All XRyan instructions use
`funct7 = 0000001` as the extension marker.

---

## Python Toolchain

This checkout includes a small Python 3 toolchain for the RTL-supported
RV32IXRyan ISA:

| Tool | Path | Purpose |
|------|------|---------|
| Assembler | `tools/assembler.py` | Converts `.s` / `.asm` source into readmemh-compatible hex or raw binary |
| Disassembler | `tools/disassembler.py` | Converts `.hex` / `.bin` machine code back into assembly |
| Emulator | `tools/emulator.py` | Runs RV32I + XRyan programs against an architectural model |
| Binary generator | `tools/binary_generator.py` | Generates `program.hex`, optional `.bin`, and optional listing files |

The assembler supports the RV32I instructions implemented by `decoder.sv`
plus `max`, `min`, `mul`, `square`, `dot`, and `div`. It also supports useful
pseudoinstructions including `li`, `mv`, `nop`, `j`, `jr`, `ret`, `beqz`, and
`bnez`.

### Quick Start

```bash
# Assemble the default example into the format expected by instr_mem.sv
python3 tools/assembler.py asm/programs/example_xryan.s -o program.hex --listing program.lst

# Disassemble a generated program
python3 tools/disassembler.py program.hex

# Run the architectural emulator with an instruction trace
python3 tools/emulator.py asm/programs/example_xryan.s --trace

# Generate both readmemh hex and raw little-endian binary
python3 tools/binary_generator.py asm/programs/example_xryan.s \
  --hex program.hex \
  --bin program.bin \
  --listing program.lst

# Run toolchain tests
python3 -m unittest discover -s tests -v
```

`program.hex` contains one 32-bit instruction word per line, which matches the
`$readmemh("program.hex", mem)` flow in `instr_mem.sv`. Raw `.bin` output is
little-endian, four bytes per instruction word.

The emulator treats `ecall` and `ebreak` as stop markers by default so assembly
programs can terminate cleanly. The RTL currently decodes SYSTEM instructions
as NOP-like operations; pass `--no-halt-on-system` if you want that behavior in
the emulator.

---

## Class Deliverable Verification

Run all commands from the repository root. The complete project check is:

```bash
scripts/run_all.sh
```

`scripts/run_all.sh` runs the same checks individually listed below:

```bash
# Regenerate program.hex/program.lst from asm/programs/example_xryan.s,
# disassemble it, and verify the emulator reaches ebreak with DOT result 70.
scripts/build_example.sh

# Run Python assembler, disassembler, emulator, and binary-generator tests.
scripts/run_tool_tests.sh

# Run Verilator lint on all RTL modules.
scripts/run_lint.sh

# Assemble tb/cpu_smoke.s, then build and run all Verilator RTL testbenches.
scripts/run_rtl_tests.sh

# Run 30 random programs on the RTL CPU and the Python emulator, comparing the
# PC, registers, and next PC after every instruction.
scripts/run_random_tests.sh
```

Expected final lines from a passing full run:

```text
PASS rtl_tests: all RTL testbenches passed
PASS random_tests: 30 programs, 25881 instructions, 45 instruction types, 0 mismatches
PASS run_all: class deliverable verification complete
```

The verification logs are written under `logs/`. Verilator build products are
written under `obj_dir/`.

### What The Tests Cover

| Command | What it proves |
|---------|----------------|
| `scripts/build_example.sh` | The default assembly example can be assembled, listed, disassembled, and run in the emulator. |
| `scripts/run_tool_tests.sh` | Python tools handle custom encodings, disassembly, emulation, branching, memory, and hex/binary round trips. |
| `scripts/run_lint.sh` | Verilator accepts the RTL modules with the documented warning policy. |
| `scripts/run_rtl_tests.sh` | Verilator testbenches pass for `alu`, `div_unit`, `regfile`, `data_mem`, `instr_mem`, `decoder`, and `cpu_top`. |
| `scripts/run_random_tests.sh` | The RTL CPU matches the Python emulator on random programs covering every supported instruction except `ecall`. |

The integrated CPU test in `tb/tb_cpu_top.sv` runs the assembled program from
`tb/cpu_smoke.s`. That smoke program verifies load, store, add, sub, signed and
unsigned byte loads, branch behavior, XRyan `max`, `min`, `mul`, `square`,
`dot`, and multi-cycle `div`.

The random test uses fixed seeds, so results are repeatable. A failure prints the
first wrong instruction and a command to rerun that program. To test more:

```bash
scripts/run_random_tests.sh --first-seed 1000 --programs 200
```

### Changing The Programs Being Run

There are two assembly programs used by the normal scripts:

| Program | Used by | Output |
|---------|---------|--------|
| `asm/programs/example_xryan.s` | `scripts/build_example.sh` and `scripts/run_all.sh` | `program.hex`, `program.lst`, `logs/example_disassembly.log`, `logs/example_emulator.log` |
| `tb/cpu_smoke.s` | `scripts/run_rtl_tests.sh` and `scripts/run_all.sh` | `logs/cpu_smoke.hex`, `logs/cpu_smoke.lst`, Verilator `tb_cpu_top` results |

To change the public example program, edit `asm/programs/example_xryan.s` and
rerun:

```bash
scripts/build_example.sh
```

That script intentionally overwrites `program.hex` and `program.lst`. The
generated `program.hex` is suitable for `instr_mem.sv` through
`$readmemh("program.hex", mem)`.

To try a different assembly file without changing the default example, run the
assembler directly:

```bash
python3 tools/assembler.py asm/programs/my_program.s -o program.hex --listing program.lst
python3 tools/disassembler.py program.hex
python3 tools/emulator.py asm/programs/my_program.s --trace
```

To change what the integrated RTL CPU smoke test runs, edit `tb/cpu_smoke.s`
and rerun:

```bash
scripts/run_rtl_tests.sh
```

`scripts/run_rtl_tests.sh` assembles that file into `logs/cpu_smoke.hex`.
`tb/tb_cpu_top.sv` instantiates `cpu_top` with
`IMEM_HEX_FILE("logs/cpu_smoke.hex")`, so the Verilator CPU test loads that
program. If the program's expected register or memory results change, update
the checks in `tb/tb_cpu_top.sv` to match the new intended behavior.

For custom RTL experiments, `cpu_top.sv` also defaults to `program.hex` when no
parameter override is used:

```systemverilog
cpu_top #(
  .IMEM_HEX_FILE("path/to/your_program.hex")
) dut (
  .clk(clk),
  .rst_n(rst_n)
);
```

Remember that `ebreak` and `ecall` stop the Python emulator by default, while
the current RTL treats SYSTEM instructions as NOP-like operations.

---

## Directory Structure

```
rv32i_xryan/
├── *.sv                    RTL modules and shared ISA package
├── tb/
│   ├── cpu_smoke.s         Assembly program used by the CPU RTL smoke test
│   ├── instr_mem_test.hex  Small readmemh fixture for instruction memory
│   ├── tb_alu.sv           Directed ALU / XRyan tests
│   ├── tb_cpu_top.sv       Integrated CPU smoke test
│   ├── tb_data_mem.sv      Data memory load/store tests
│   ├── tb_decoder.sv       Decoder/control-signal tests
│   ├── tb_div_unit.sv      Directed divider tests
│   ├── tb_instr_mem.sv     Instruction memory readmemh tests
│   ├── tb_lockstep.sv      CPU trace for the random tests
│   └── tb_regfile.sv       Register file tests
├── asm/
│   ├── programs/           Example assembly programs
├── tools/                  Python assembler/disassembler/emulator/generator
├── tests/                  Python toolchain tests
├── scripts/
│   ├── build_example.sh    Regenerate example artifacts
│   ├── run_tool_tests.sh   Python toolchain tests
│   ├── run_lint.sh         Verilator lint
│   ├── run_rtl_tests.sh    RTL testbenches
│   ├── run_random_tests.*  Random CPU-versus-emulator comparison
│   └── run_all.sh          Full class-deliverable check
└── docs/
    └── verification_summary.md
```

---

## Development Phases

| Phase | Instructions | Status |
|-------|-------------|--------|
| 1 | MAX, MIN | ✅ |
| 2 | MUL | ✅ |
| 3 | SQUARE | ✅ |
| 4 | DOT | ✅ |
| 5 | DIV | ✅ |

---

## Authors & License

Educational project — MIT License.  
Inspired by the RISC-V ISA specification (riscv.org).
