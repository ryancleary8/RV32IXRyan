# Ryan_ISA
# File: tb/cpu_smoke.s
# Author: Ryan Cleary
# Copyright (c) 2026 Ryan Cleary
# License: MIT; see LICENSE.
#
# Purpose:
#   Exercise core CPU datapath features for the top-level RTL smoke test.

    li      x1, 10
    li      x2, 3
    add     x3, x1, x2
    sub     x4, x1, x2

    sw      x3, 0(x0)
    lw      x5, 0(x0)
    sb      x4, 4(x0)
    lb      x6, 4(x0)

    li      x7, -1
    sb      x7, 5(x0)
    lb      x8, 5(x0)
    lbu     x9, 5(x0)

    max     x10, x3, x4
    min     x11, x3, x4
    mul     x12, x2, x4
    square  x13, x2

    li      x14, 0x04030201
    li      x15, 0x08070605
    dot     x16, x14, x15

    div     x17, x12, x2
    li      x18, 55
    beq     x17, x4, done
    li      x18, 1

done:
    addi    x19, x0, 99
