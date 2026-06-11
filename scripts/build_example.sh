#!/usr/bin/env bash
# Ryan_ISA
# File: scripts/build_example.sh
# Author: Ryan Cleary
# Copyright (c) 2026 Ryan Cleary
# License: MIT; see LICENSE.
#
# Purpose:
#   Regenerate example artifacts and verify the emulator trace for the sample program.

set -euo pipefail

cd "$(dirname "$0")/.."
mkdir -p logs

python3 tools/assembler.py asm/programs/example_xryan.s -o program.hex --listing program.lst
python3 tools/disassembler.py program.hex > logs/example_disassembly.log
python3 tools/emulator.py asm/programs/example_xryan.s --trace > logs/example_emulator.log

grep -q "halted: ebreak" logs/example_emulator.log
grep -q "x10=0x00000046" logs/example_emulator.log

echo "PASS build_example: regenerated program.hex/program.lst and verified emulator trace"
