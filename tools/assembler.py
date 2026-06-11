#!/usr/bin/env python3
# Ryan_ISA
# File: tools/assembler.py
# Author: Ryan Cleary
# Copyright (c) 2026 Ryan Cleary
# License: MIT; see LICENSE.
#
# Purpose:
#   Expose the command-line assembler entrypoint.

from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))

from rv32ixryan import assembler_main


if __name__ == "__main__":
    raise SystemExit(assembler_main())
