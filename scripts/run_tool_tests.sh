#!/usr/bin/env bash
# Ryan_ISA
# File: scripts/run_tool_tests.sh
# Author: Ryan Cleary
# Copyright (c) 2026 Ryan Cleary
# License: MIT; see LICENSE.
#
# Purpose:
#   Run the Python unit tests for the ISA tooling.

set -euo pipefail

cd "$(dirname "$0")/.."
mkdir -p logs

python3 -m unittest discover -s tests -v 2>&1 | tee logs/tool_tests.log
