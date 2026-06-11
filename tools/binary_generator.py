#!/usr/bin/env python3
# Ryan_ISA
# File: tools/binary_generator.py
# Author: Ryan Cleary
# Copyright (c) 2026 Ryan Cleary
# License: MIT; see LICENSE.
#
# Purpose:
#   Expose the command-line binary generator entrypoint.

from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))

from rv32ixryan import binary_generator_main


if __name__ == "__main__":
    raise SystemExit(binary_generator_main())
