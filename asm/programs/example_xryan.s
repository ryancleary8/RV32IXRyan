# Ryan_ISA
# File: asm/programs/example_xryan.s
# Author: Ryan Cleary
# Copyright (c) 2026 Ryan Cleary
# License: MIT; see LICENSE.
#
# Purpose:
#   Demonstrate XRyan custom instructions for assembler, listing, and emulator checks.

# RV32IXRyan smoke program for the Python tools.
# ebreak is used as an emulator stop marker. The RTL currently treats SYSTEM as
# NOP-like, so omit it for RTL programs that should continue running.

    li      x1, 10
    li      x2, 20
    max     x3, x1, x2
    min     x4, x1, x2
    mul     x5, x3, x2
    square  x6, x3
    div     x7, x5, x3

    # DOT lanes are signed int8 values from low byte to high byte.
    # x8 = [1, 2, 3, 4], x9 = [5, 6, 7, 8], result = 70.
    li      x8, 0x04030201
    li      x9, 0x08070605
    dot     x10, x8, x9

    sw      x10, 0(x0)
    lw      x11, 0(x0)
    beq     x10, x11, done
    li      x12, 1

done:
    ebreak
