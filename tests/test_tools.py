# Ryan_ISA
# File: tests/test_tools.py
# Author: Ryan Cleary
# Copyright (c) 2026 Ryan Cleary
# License: MIT; see LICENSE.
#
# Purpose:
#   Verify assembler, disassembler, binary helpers, emulator behavior, and encoding constants.

import tempfile
import unittest
from pathlib import Path

from tools.rv32ixryan import (
    Emulator,
    assemble_source,
    decode_instruction,
    encode_r,
    read_binary_words,
    read_hex_words,
    s32,
    words_to_binary,
    words_to_hex,
    OP_CUSTOM0,
    OP_CUSTOM1,
    XRYAN_F7,
)


class RV32IXRyanToolTests(unittest.TestCase):
    def test_custom_encodings_match_package_constants(self):
        program = assemble_source(
            """
            max x3, x1, x2
            min x4, x1, x2
            mul x5, x1, x2
            square x6, x1
            dot x7, x1, x2
            div x8, x1, x2
            """
        )
        self.assertEqual(program.words[0], encode_r(XRYAN_F7, 2, 1, 0, 3, OP_CUSTOM0))
        self.assertEqual(program.words[1], encode_r(XRYAN_F7, 2, 1, 1, 4, OP_CUSTOM0))
        self.assertEqual(program.words[2], encode_r(XRYAN_F7, 2, 1, 2, 5, OP_CUSTOM0))
        self.assertEqual(program.words[3], encode_r(XRYAN_F7, 0, 1, 3, 6, OP_CUSTOM0))
        self.assertEqual(program.words[4], encode_r(XRYAN_F7, 2, 1, 4, 7, OP_CUSTOM0))
        self.assertEqual(program.words[5], encode_r(XRYAN_F7, 2, 1, 0, 8, OP_CUSTOM1))

    def test_disassembler_decodes_custom_instruction(self):
        word = assemble_source("dot x10, x8, x9\n").words[0]
        self.assertEqual(decode_instruction(word), "dot x10, x8, x9")

    def test_emulator_runs_custom_math(self):
        source = """
            li x1, 10
            li x2, -5
            max x3, x1, x2
            min x4, x1, x2
            mul x5, x2, x2
            square x6, x2
            div x7, x1, x2
            li x8, 0x0102ff80
            li x9, 0x02010102
            dot x10, x8, x9
            ebreak
        """
        emu = Emulator(assemble_source(source).words)
        emu.run()
        self.assertEqual(emu.regs[3], 10)
        self.assertEqual(s32(emu.regs[4]), -5)
        self.assertEqual(emu.regs[5], 25)
        self.assertEqual(emu.regs[6], 25)
        self.assertEqual(s32(emu.regs[7]), -2)
        self.assertEqual(s32(emu.regs[10]), -253)

    def test_emulator_memory_and_branch(self):
        source = """
            li x1, 0
            li x2, 0x12345678
            sw x2, 0(x1)
            lb x3, 0(x1)
            lbu x4, 3(x1)
            lw x5, 0(x1)
            beq x5, x2, done
            li x6, 1
        done:
            addi x6, x6, 2
            ebreak
        """
        emu = Emulator(assemble_source(source).words)
        emu.run()
        self.assertEqual(emu.regs[3], 0x78)
        self.assertEqual(emu.regs[4], 0x12)
        self.assertEqual(emu.regs[5], 0x12345678)
        self.assertEqual(emu.regs[6], 2)

    def test_hex_and_binary_round_trip(self):
        words = assemble_source("li x1, 0x12345678\nadd x2, x1, x1\n").words
        self.assertEqual(read_hex_words(words_to_hex(words)), words)
        self.assertEqual(read_binary_words(words_to_binary(words)), words)

    def test_symbolic_li_has_stable_width(self):
        program = assemble_source(
            """
            li x1, target
            addi x2, x0, 7
        target:
            ebreak
            """
        )
        self.assertEqual(program.symbols["target"], 12)
        self.assertEqual(len(program.words), 4)

    def test_file_assembly_smoke(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "program.s"
            path.write_text("li a0, 42\nebreak\n", encoding="utf-8")
            program = assemble_source(path.read_text(encoding="utf-8"), path=str(path))
            emu = Emulator(program.words)
            emu.run()
            self.assertEqual(emu.regs[10], 42)


if __name__ == "__main__":
    unittest.main()
