#!/usr/bin/env bash
# Ryan_ISA
# File: scripts/run_rtl_tests.sh
# Author: Ryan Cleary
# Copyright (c) 2026 Ryan Cleary
# License: MIT; see LICENSE.
#
# Purpose:
#   Build and run all Verilator RTL testbenches.

set -euo pipefail

cd "$(dirname "$0")/.."
mkdir -p logs obj_dir

python3 tools/assembler.py tb/cpu_smoke.s -o logs/cpu_smoke.hex --listing logs/cpu_smoke.lst

VERILATOR_CFLAGS=()
if command -v xcrun >/dev/null 2>&1; then
  SDK_PATH="$(xcrun --show-sdk-path 2>/dev/null || true)"
  if [[ -n "${SDK_PATH}" && -f "${SDK_PATH}/usr/include/c++/v1/cstdint" ]]; then
    VERILATOR_CFLAGS+=("-CFLAGS" "-isystem ${SDK_PATH}/usr/include/c++/v1")
  fi
fi

run_tb() {
  local top="$1"
  shift
  rm -rf "obj_dir/${top}"
  verilator --binary --timing -Wall \
    -Wno-IMPORTSTAR \
    -Wno-TIMESCALEMOD \
    -Wno-UNUSEDPARAM \
    -Wno-UNUSEDSIGNAL \
    "${VERILATOR_CFLAGS[@]}" \
    --top-module "${top}" \
    --Mdir "obj_dir/${top}" "$@" "tb/${top}.sv" \
    2>&1 | tee "logs/${top}_build.log"
  "obj_dir/${top}/V${top}" 2>&1 | tee "logs/${top}.log"
}

run_tb tb_alu rv32i_xryan_pkg.sv alu.sv
run_tb tb_div_unit div_unit.sv
run_tb tb_regfile regfile.sv
run_tb tb_data_mem data_mem.sv
run_tb tb_instr_mem instr_mem.sv
run_tb tb_decoder rv32i_xryan_pkg.sv decoder.sv
run_tb tb_cpu_top \
  rv32i_xryan_pkg.sv \
  decoder.sv \
  regfile.sv \
  alu.sv \
  div_unit.sv \
  data_mem.sv \
  instr_mem.sv \
  cpu_top.sv

echo "PASS rtl_tests: all RTL testbenches passed"
