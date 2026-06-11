#!/usr/bin/env bash
# Ryan_ISA
# File: scripts/run_lint.sh
# Author: Ryan Cleary
# Copyright (c) 2026 Ryan Cleary
# License: MIT; see LICENSE.
#
# Purpose:
#   Run Verilator lint over the maintained RTL source set.

set -euo pipefail

cd "$(dirname "$0")/.."
mkdir -p logs

verilator --lint-only --timing -Wall -Wno-IMPORTSTAR \
  rv32i_xryan_pkg.sv \
  alu.sv \
  div_unit.sv \
  regfile.sv \
  data_mem.sv \
  instr_mem.sv \
  decoder.sv \
  cpu_top.sv \
  2>&1 | tee logs/verilator_lint.log

echo "PASS lint: Verilator lint completed"
