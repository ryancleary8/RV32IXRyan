#!/usr/bin/env bash
# Ryan_ISA
# File: scripts/run_random_tests.sh
# Author: Ryan Cleary
# Copyright (c) 2026 Ryan Cleary
# License: MIT; see LICENSE.
#
# Purpose:
#   Build the CPU simulator and compare random programs with the emulator.
#   Options such as --programs 100 are passed to run_random_tests.py.

set -euo pipefail

cd "$(dirname "$0")/.."
mkdir -p logs obj_dir

VERILATOR_CFLAGS=()
if command -v xcrun >/dev/null 2>&1; then
  SDK_PATH="$(xcrun --show-sdk-path 2>/dev/null || true)"
  if [[ -n "${SDK_PATH}" && -f "${SDK_PATH}/usr/include/c++/v1/cstdint" ]]; then
    VERILATOR_CFLAGS+=("-CFLAGS" "-isystem ${SDK_PATH}/usr/include/c++/v1")
  fi
fi

rm -rf obj_dir/tb_lockstep
verilator --binary --timing -Wall \
  -Wno-IMPORTSTAR \
  -Wno-TIMESCALEMOD \
  -Wno-UNUSEDPARAM \
  -Wno-UNUSEDSIGNAL \
  "${VERILATOR_CFLAGS[@]}" \
  --top-module tb_lockstep \
  --Mdir obj_dir/tb_lockstep \
  rv32i_xryan_pkg.sv \
  decoder.sv \
  regfile.sv \
  alu.sv \
  div_unit.sv \
  data_mem.sv \
  instr_mem.sv \
  cpu_top.sv \
  tb/tb_lockstep.sv \
  2>&1 | tee logs/tb_lockstep_build.log

python3 scripts/run_random_tests.py "$@" 2>&1 | tee logs/random_tests.log
