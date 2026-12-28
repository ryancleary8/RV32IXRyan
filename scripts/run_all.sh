#!/usr/bin/env bash
# Ryan_ISA
# File: scripts/run_all.sh
# Author: Ryan Cleary
# Copyright (c) 2026 Ryan Cleary
# License: MIT; see LICENSE.
#
# Purpose:
#   Run the full class-deliverable verification sequence.

set -euo pipefail

cd "$(dirname "$0")/.."

scripts/build_example.sh
scripts/run_tool_tests.sh
scripts/run_lint.sh
scripts/run_rtl_tests.sh
scripts/run_random_tests.sh

echo "PASS run_all: class deliverable verification complete"
