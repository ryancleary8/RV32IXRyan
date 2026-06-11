#!/usr/bin/env python3
# Ryan_ISA
# File: tools/rv32ixryan.py
# Author: Ryan Cleary
# Copyright (c) 2026 Ryan Cleary
# License: MIT; see LICENSE.
#
# Purpose:
#   Implement the shared RV32IXRyan assembler, disassembler, binary, and emulator logic.

"""Assembler, disassembler, binary, and emulator support for RV32IXRyan.

The constants and execution behavior in this file are derived from the local
SystemVerilog files in this checkout:

* rv32i_xryan_pkg.sv
* decoder.sv
* alu.sv
* data_mem.sv
* div_unit.sv
"""

from __future__ import annotations

import argparse
import re
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Iterable, Sequence


MASK32 = 0xFFFF_FFFF
INT32_MIN = -(1 << 31)
INT32_MAX = (1 << 31) - 1

OP_LUI = 0b0110111
OP_AUIPC = 0b0010111
OP_JAL = 0b1101111
OP_JALR = 0b1100111
OP_BRANCH = 0b1100011
OP_LOAD = 0b0000011
OP_STORE = 0b0100011
OP_IMM = 0b0010011
OP_REG = 0b0110011
OP_FENCE = 0b0001111
OP_SYSTEM = 0b1110011
OP_CUSTOM0 = 0b0001011
OP_CUSTOM1 = 0b0101011

XRYAN_F7 = 0b0000001

BRANCH_FUNCT3 = {
    "beq": 0b000,
    "bne": 0b001,
    "blt": 0b100,
    "bge": 0b101,
    "bltu": 0b110,
    "bgeu": 0b111,
}

LOAD_FUNCT3 = {
    "lb": 0b000,
    "lh": 0b001,
    "lw": 0b010,
    "lbu": 0b100,
    "lhu": 0b101,
}

STORE_FUNCT3 = {
    "sb": 0b000,
    "sh": 0b001,
    "sw": 0b010,
}

IMM_FUNCT3 = {
    "addi": 0b000,
    "slti": 0b010,
    "sltiu": 0b011,
    "xori": 0b100,
    "ori": 0b110,
    "andi": 0b111,
}

SHIFT_IMM = {
    "slli": (0b001, 0b0000000),
    "srli": (0b101, 0b0000000),
    "srai": (0b101, 0b0100000),
}

REG_FUNCTS = {
    "add": (0b0000000, 0b000),
    "sub": (0b0100000, 0b000),
    "sll": (0b0000000, 0b001),
    "slt": (0b0000000, 0b010),
    "sltu": (0b0000000, 0b011),
    "xor": (0b0000000, 0b100),
    "srl": (0b0000000, 0b101),
    "sra": (0b0100000, 0b101),
    "or": (0b0000000, 0b110),
    "and": (0b0000000, 0b111),
}

XRYAN_FUNCT3 = {
    "max": 0b000,
    "min": 0b001,
    "mul": 0b010,
    "square": 0b011,
    "dot": 0b100,
}

ABI_REGS = {
    "zero": 0,
    "ra": 1,
    "sp": 2,
    "gp": 3,
    "tp": 4,
    "t0": 5,
    "t1": 6,
    "t2": 7,
    "s0": 8,
    "fp": 8,
    "s1": 9,
    "a0": 10,
    "a1": 11,
    "a2": 12,
    "a3": 13,
    "a4": 14,
    "a5": 15,
    "a6": 16,
    "a7": 17,
    "s2": 18,
    "s3": 19,
    "s4": 20,
    "s5": 21,
    "s6": 22,
    "s7": 23,
    "s8": 24,
    "s9": 25,
    "s10": 26,
    "s11": 27,
    "t3": 28,
    "t4": 29,
    "t5": 30,
    "t6": 31,
}

IGNORED_DIRECTIVES = {
    ".text",
    ".data",
    ".section",
    ".globl",
    ".global",
    ".align",
    ".p2align",
    ".option",
}


class AssemblerError(Exception):
    """Raised when assembly source cannot be encoded."""


class DisassemblerError(Exception):
    """Raised when an input binary/hex file cannot be decoded."""


class EmulatorError(Exception):
    """Raised when emulation reaches an illegal state or instruction."""


@dataclass(frozen=True)
class SourceStatement:
    text: str
    line_no: int
    pc: int
    path: str = "<string>"


@dataclass(frozen=True)
class AssembledProgram:
    words: list[int]
    symbols: dict[str, int]
    base_address: int = 0


@dataclass(frozen=True)
class StepTrace:
    pc: int
    word: int
    asm: str
    next_pc: int
    changes: dict[str, int] = field(default_factory=dict)


def u32(value: int) -> int:
    return value & MASK32


def s32(value: int) -> int:
    value &= MASK32
    return value - (1 << 32) if value & (1 << 31) else value


def sign_extend(value: int, bits: int) -> int:
    sign_bit = 1 << (bits - 1)
    value &= (1 << bits) - 1
    return value - (1 << bits) if value & sign_bit else value


def reg_name(reg: int) -> str:
    if not 0 <= reg <= 31:
        raise ValueError(f"register index out of range: {reg}")
    return f"x{reg}"


def parse_reg(token: str) -> int:
    name = token.strip().lower()
    if re.fullmatch(r"x([0-9]|[12][0-9]|3[01])", name):
        return int(name[1:])
    if name in ABI_REGS:
        return ABI_REGS[name]
    raise AssemblerError(f"unknown register '{token}'")


def _strip_comment(line: str) -> str:
    for marker in ("//", "#", ";"):
        idx = line.find(marker)
        if idx != -1:
            line = line[:idx]
    return line.strip()


def _split_mnemonic(statement: str) -> tuple[str, str]:
    parts = statement.strip().split(None, 1)
    if not parts:
        raise AssemblerError("empty statement")
    mnemonic = parts[0].lower()
    rest = parts[1] if len(parts) > 1 else ""
    return mnemonic, rest


def split_operands(rest: str) -> list[str]:
    rest = rest.strip()
    if not rest:
        return []
    if "," in rest:
        return [part.strip() for part in rest.split(",") if part.strip()]
    return [part.strip() for part in rest.split() if part.strip()]


def parse_expr(expr: str, symbols: dict[str, int] | None = None) -> int:
    expr = expr.strip().replace("_", "")
    if not expr:
        raise AssemblerError("empty expression")

    try:
        return int(expr, 0)
    except ValueError:
        pass

    total = 0
    pos = 0
    for match in re.finditer(r"([+-]?)([^+-]+)", expr):
        if match.start() != pos:
            raise AssemblerError(f"could not parse expression '{expr}'")
        sign, atom = match.groups()
        atom = atom.strip()
        pos = match.end()
        if not atom:
            raise AssemblerError(f"could not parse expression '{expr}'")
        try:
            value = int(atom, 0)
        except ValueError:
            if symbols is None or atom not in symbols:
                raise AssemblerError(f"unknown symbol '{atom}'") from None
            value = symbols[atom]
        total += -value if sign == "-" else value
    if pos != len(expr):
        raise AssemblerError(f"could not parse expression '{expr}'")
    return total


def _is_plain_number(expr: str) -> bool:
    try:
        int(expr.strip().replace("_", ""), 0)
        return True
    except ValueError:
        return False


def _target_offset(token: str, pc: int, symbols: dict[str, int]) -> int:
    value = parse_expr(token, symbols)
    return value if _is_plain_number(token) else value - pc


def _require_count(mnemonic: str, operands: Sequence[str], count: int) -> None:
    if len(operands) != count:
        raise AssemblerError(
            f"{mnemonic} expects {count} operand(s), got {len(operands)}"
        )


def _check_signed(value: int, bits: int, what: str) -> None:
    lo = -(1 << (bits - 1))
    hi = (1 << (bits - 1)) - 1
    if not lo <= value <= hi:
        raise AssemblerError(f"{what} {value} does not fit signed {bits} bits")


def _check_unsigned(value: int, bits: int, what: str) -> None:
    if not 0 <= value < (1 << bits):
        raise AssemblerError(f"{what} {value} does not fit unsigned {bits} bits")


def _check_aligned(value: int, alignment: int, what: str) -> None:
    if value % alignment != 0:
        raise AssemblerError(f"{what} {value} is not {alignment}-byte aligned")


def encode_r(funct7: int, rs2: int, rs1: int, funct3: int, rd: int, opcode: int) -> int:
    return (
        ((funct7 & 0x7F) << 25)
        | ((rs2 & 0x1F) << 20)
        | ((rs1 & 0x1F) << 15)
        | ((funct3 & 0x7) << 12)
        | ((rd & 0x1F) << 7)
        | (opcode & 0x7F)
    )


def encode_i(imm: int, rs1: int, funct3: int, rd: int, opcode: int) -> int:
    _check_signed(imm, 12, "immediate")
    imm &= 0xFFF
    return (
        (imm << 20)
        | ((rs1 & 0x1F) << 15)
        | ((funct3 & 0x7) << 12)
        | ((rd & 0x1F) << 7)
        | (opcode & 0x7F)
    )


def encode_i_raw(imm12: int, rs1: int, funct3: int, rd: int, opcode: int) -> int:
    _check_unsigned(imm12, 12, "raw immediate")
    return (
        ((imm12 & 0xFFF) << 20)
        | ((rs1 & 0x1F) << 15)
        | ((funct3 & 0x7) << 12)
        | ((rd & 0x1F) << 7)
        | (opcode & 0x7F)
    )


def encode_s(imm: int, rs2: int, rs1: int, funct3: int, opcode: int) -> int:
    _check_signed(imm, 12, "store offset")
    imm &= 0xFFF
    return (
        ((imm >> 5) << 25)
        | ((rs2 & 0x1F) << 20)
        | ((rs1 & 0x1F) << 15)
        | ((funct3 & 0x7) << 12)
        | ((imm & 0x1F) << 7)
        | (opcode & 0x7F)
    )


def encode_b(imm: int, rs2: int, rs1: int, funct3: int, opcode: int = OP_BRANCH) -> int:
    _check_aligned(imm, 2, "branch offset")
    _check_signed(imm, 13, "branch offset")
    imm &= 0x1FFF
    return (
        (((imm >> 12) & 0x1) << 31)
        | (((imm >> 5) & 0x3F) << 25)
        | ((rs2 & 0x1F) << 20)
        | ((rs1 & 0x1F) << 15)
        | ((funct3 & 0x7) << 12)
        | (((imm >> 1) & 0xF) << 8)
        | (((imm >> 11) & 0x1) << 7)
        | (opcode & 0x7F)
    )


def encode_u(imm20: int, rd: int, opcode: int) -> int:
    _check_unsigned(imm20, 20, "upper immediate")
    return ((imm20 & 0xFFFFF) << 12) | ((rd & 0x1F) << 7) | (opcode & 0x7F)


def encode_j(imm: int, rd: int, opcode: int = OP_JAL) -> int:
    _check_aligned(imm, 2, "jump offset")
    _check_signed(imm, 21, "jump offset")
    imm &= 0x1F_FFFF
    return (
        (((imm >> 20) & 0x1) << 31)
        | (((imm >> 1) & 0x3FF) << 21)
        | (((imm >> 11) & 0x1) << 20)
        | (((imm >> 12) & 0xFF) << 12)
        | ((rd & 0x1F) << 7)
        | (opcode & 0x7F)
    )


def parse_mem_operand(token: str) -> tuple[int, int]:
    match = re.fullmatch(r"\s*([^()]*)\(([^()]+)\)\s*", token)
    if not match:
        raise AssemblerError(f"memory operand must look like offset(rs1): '{token}'")
    offset_text, reg_text = match.groups()
    offset = parse_expr(offset_text.strip() or "0")
    return offset, parse_reg(reg_text)


def _li_words(rd: int, value: int, *, force_wide: bool = False) -> list[tuple[str, list[str]]]:
    if value < INT32_MIN or value > MASK32:
        raise AssemblerError(f"li immediate {value} is outside 32-bit range")
    signed = s32(value)
    if not force_wide and -(1 << 11) <= signed <= (1 << 11) - 1:
        return [("addi", [reg_name(rd), "x0", str(signed)])]

    hi = (signed + 0x800) >> 12
    lo = signed - (hi << 12)
    words: list[tuple[str, list[str]]] = [("lui", [reg_name(rd), str(hi & 0xFFFFF)])]
    if force_wide or lo:
        words.append(("addi", [reg_name(rd), reg_name(rd), str(lo)]))
    return words


def _statement_word_count(statement: str) -> int:
    mnemonic, rest = _split_mnemonic(statement)
    operands = split_operands(rest)
    if mnemonic.startswith("."):
        if mnemonic == ".word":
            return len(operands)
        if mnemonic in IGNORED_DIRECTIVES:
            return 0
        raise AssemblerError(f"unsupported directive '{mnemonic}'")
    if mnemonic == "li":
        _require_count(mnemonic, operands, 2)
        if not _is_plain_number(operands[1]):
            return 2
        value = parse_expr(operands[1])
        return len(_li_words(parse_reg(operands[0]), value))
    return 1


def _collect_statements(source: str, path: str, base_address: int) -> tuple[list[SourceStatement], dict[str, int]]:
    statements: list[SourceStatement] = []
    symbols: dict[str, int] = {}
    pc = base_address
    label_re = re.compile(r"^([A-Za-z_.$][A-Za-z0-9_.$]*):")

    for line_no, raw_line in enumerate(source.splitlines(), 1):
        line = _strip_comment(raw_line)
        if not line:
            continue
        while True:
            match = label_re.match(line)
            if not match:
                break
            label = match.group(1)
            if label in symbols:
                raise AssemblerError(f"{path}:{line_no}: duplicate label '{label}'")
            symbols[label] = pc
            line = line[match.end() :].strip()
            if not line:
                break
        if not line:
            continue
        statements.append(SourceStatement(line, line_no, pc, path))
        try:
            pc += 4 * _statement_word_count(line)
        except AssemblerError as exc:
            raise AssemblerError(f"{path}:{line_no}: {exc}") from None

    return statements, symbols


def assemble_source(source: str, *, path: str = "<string>", base_address: int = 0) -> AssembledProgram:
    statements, symbols = _collect_statements(source, path, base_address)
    words: list[int] = []
    for statement in statements:
        try:
            encoded = _encode_statement(statement.text, statement.pc, symbols)
            expected_count = _statement_word_count(statement.text)
        except AssemblerError as exc:
            raise AssemblerError(f"{statement.path}:{statement.line_no}: {exc}") from None
        if len(encoded) != expected_count:
            raise AssemblerError(
                f"{statement.path}:{statement.line_no}: internal expansion size mismatch"
            )
        words.extend(encoded)
    return AssembledProgram(words=words, symbols=symbols, base_address=base_address)


def assemble_file(path: Path, *, base_address: int = 0) -> AssembledProgram:
    return assemble_source(
        path.read_text(encoding="utf-8"),
        path=str(path),
        base_address=base_address,
    )


def _encode_statement(statement: str, pc: int, symbols: dict[str, int]) -> list[int]:
    mnemonic, rest = _split_mnemonic(statement)
    operands = split_operands(rest)

    if mnemonic.startswith("."):
        if mnemonic == ".word":
            return [u32(parse_expr(operand, symbols)) for operand in operands]
        if mnemonic in IGNORED_DIRECTIVES:
            return []
        raise AssemblerError(f"unsupported directive '{mnemonic}'")

    if mnemonic == "nop":
        _require_count(mnemonic, operands, 0)
        return [_encode_instruction("addi", ["x0", "x0", "0"], pc, symbols)]
    if mnemonic == "li":
        _require_count(mnemonic, operands, 2)
        rd = parse_reg(operands[0])
        value = parse_expr(operands[1], symbols)
        force_wide = not _is_plain_number(operands[1])
        encoded: list[int] = []
        cur_pc = pc
        for real_mnemonic, real_operands in _li_words(rd, value, force_wide=force_wide):
            encoded.append(_encode_instruction(real_mnemonic, real_operands, cur_pc, symbols))
            cur_pc += 4
        return encoded
    if mnemonic == "mv":
        _require_count(mnemonic, operands, 2)
        return [_encode_instruction("addi", [operands[0], operands[1], "0"], pc, symbols)]
    if mnemonic == "not":
        _require_count(mnemonic, operands, 2)
        return [_encode_instruction("xori", [operands[0], operands[1], "-1"], pc, symbols)]
    if mnemonic == "neg":
        _require_count(mnemonic, operands, 2)
        return [_encode_instruction("sub", [operands[0], "x0", operands[1]], pc, symbols)]
    if mnemonic == "j":
        _require_count(mnemonic, operands, 1)
        return [_encode_instruction("jal", ["x0", operands[0]], pc, symbols)]
    if mnemonic == "jr":
        _require_count(mnemonic, operands, 1)
        return [_encode_instruction("jalr", ["x0", f"0({operands[0]})"], pc, symbols)]
    if mnemonic == "ret":
        _require_count(mnemonic, operands, 0)
        return [_encode_instruction("jalr", ["x0", "0(x1)"], pc, symbols)]
    if mnemonic == "beqz":
        _require_count(mnemonic, operands, 2)
        return [_encode_instruction("beq", [operands[0], "x0", operands[1]], pc, symbols)]
    if mnemonic == "bnez":
        _require_count(mnemonic, operands, 2)
        return [_encode_instruction("bne", [operands[0], "x0", operands[1]], pc, symbols)]
    if mnemonic == "bgt":
        _require_count(mnemonic, operands, 3)
        return [_encode_instruction("blt", [operands[1], operands[0], operands[2]], pc, symbols)]
    if mnemonic == "ble":
        _require_count(mnemonic, operands, 3)
        return [_encode_instruction("bge", [operands[1], operands[0], operands[2]], pc, symbols)]
    if mnemonic == "bgtu":
        _require_count(mnemonic, operands, 3)
        return [_encode_instruction("bltu", [operands[1], operands[0], operands[2]], pc, symbols)]
    if mnemonic == "bleu":
        _require_count(mnemonic, operands, 3)
        return [_encode_instruction("bgeu", [operands[1], operands[0], operands[2]], pc, symbols)]

    return [_encode_instruction(mnemonic, operands, pc, symbols)]


def _encode_instruction(mnemonic: str, operands: list[str], pc: int, symbols: dict[str, int]) -> int:
    if mnemonic in REG_FUNCTS:
        _require_count(mnemonic, operands, 3)
        rd, rs1, rs2 = (parse_reg(operand) for operand in operands)
        funct7, funct3 = REG_FUNCTS[mnemonic]
        return encode_r(funct7, rs2, rs1, funct3, rd, OP_REG)

    if mnemonic in IMM_FUNCT3:
        _require_count(mnemonic, operands, 3)
        rd = parse_reg(operands[0])
        rs1 = parse_reg(operands[1])
        imm = parse_expr(operands[2], symbols)
        return encode_i(imm, rs1, IMM_FUNCT3[mnemonic], rd, OP_IMM)

    if mnemonic in SHIFT_IMM:
        _require_count(mnemonic, operands, 3)
        rd = parse_reg(operands[0])
        rs1 = parse_reg(operands[1])
        shamt = parse_expr(operands[2], symbols)
        _check_unsigned(shamt, 5, "shift amount")
        funct3, funct7 = SHIFT_IMM[mnemonic]
        return encode_i_raw((funct7 << 5) | shamt, rs1, funct3, rd, OP_IMM)

    if mnemonic in LOAD_FUNCT3:
        _require_count(mnemonic, operands, 2)
        rd = parse_reg(operands[0])
        imm, rs1 = parse_mem_operand(operands[1])
        return encode_i(imm, rs1, LOAD_FUNCT3[mnemonic], rd, OP_LOAD)

    if mnemonic in STORE_FUNCT3:
        _require_count(mnemonic, operands, 2)
        rs2 = parse_reg(operands[0])
        imm, rs1 = parse_mem_operand(operands[1])
        return encode_s(imm, rs2, rs1, STORE_FUNCT3[mnemonic], OP_STORE)

    if mnemonic in BRANCH_FUNCT3:
        _require_count(mnemonic, operands, 3)
        rs1 = parse_reg(operands[0])
        rs2 = parse_reg(operands[1])
        offset = _target_offset(operands[2], pc, symbols)
        return encode_b(offset, rs2, rs1, BRANCH_FUNCT3[mnemonic])

    if mnemonic == "lui":
        _require_count(mnemonic, operands, 2)
        return encode_u(parse_expr(operands[1], symbols), parse_reg(operands[0]), OP_LUI)

    if mnemonic == "auipc":
        _require_count(mnemonic, operands, 2)
        return encode_u(parse_expr(operands[1], symbols), parse_reg(operands[0]), OP_AUIPC)

    if mnemonic == "jal":
        if len(operands) == 1:
            rd = 1
            target = operands[0]
        elif len(operands) == 2:
            rd = parse_reg(operands[0])
            target = operands[1]
        else:
            raise AssemblerError(f"{mnemonic} expects 1 or 2 operands, got {len(operands)}")
        return encode_j(_target_offset(target, pc, symbols), rd)

    if mnemonic == "jalr":
        if len(operands) == 2:
            rd = parse_reg(operands[0])
            imm, rs1 = parse_mem_operand(operands[1])
        elif len(operands) == 3:
            rd = parse_reg(operands[0])
            rs1 = parse_reg(operands[1])
            imm = parse_expr(operands[2], symbols)
        else:
            raise AssemblerError(f"{mnemonic} expects 2 or 3 operands, got {len(operands)}")
        return encode_i(imm, rs1, 0b000, rd, OP_JALR)

    if mnemonic == "fence":
        if operands and operands != ["0"]:
            raise AssemblerError("only plain 'fence' is supported")
        return 0x0000000F

    if mnemonic == "ecall":
        _require_count(mnemonic, operands, 0)
        return 0x00000073

    if mnemonic == "ebreak":
        _require_count(mnemonic, operands, 0)
        return 0x00100073

    if mnemonic in XRYAN_FUNCT3:
        if mnemonic == "square":
            _require_count(mnemonic, operands, 2)
            rd = parse_reg(operands[0])
            rs1 = parse_reg(operands[1])
            rs2 = 0
        else:
            _require_count(mnemonic, operands, 3)
            rd = parse_reg(operands[0])
            rs1 = parse_reg(operands[1])
            rs2 = parse_reg(operands[2])
        return encode_r(XRYAN_F7, rs2, rs1, XRYAN_FUNCT3[mnemonic], rd, OP_CUSTOM0)

    if mnemonic == "div":
        _require_count(mnemonic, operands, 3)
        rd = parse_reg(operands[0])
        rs1 = parse_reg(operands[1])
        rs2 = parse_reg(operands[2])
        return encode_r(XRYAN_F7, rs2, rs1, 0b000, rd, OP_CUSTOM1)

    raise AssemblerError(f"unknown instruction '{mnemonic}'")


def imm_i(word: int) -> int:
    return sign_extend(word >> 20, 12)


def imm_s(word: int) -> int:
    return sign_extend(((word >> 25) << 5) | ((word >> 7) & 0x1F), 12)


def imm_b(word: int) -> int:
    raw = (
        (((word >> 31) & 0x1) << 12)
        | (((word >> 7) & 0x1) << 11)
        | (((word >> 25) & 0x3F) << 5)
        | (((word >> 8) & 0xF) << 1)
    )
    return sign_extend(raw, 13)


def imm_u(word: int) -> int:
    return word & 0xFFFFF000


def imm_j(word: int) -> int:
    raw = (
        (((word >> 31) & 0x1) << 20)
        | (((word >> 12) & 0xFF) << 12)
        | (((word >> 20) & 0x1) << 11)
        | (((word >> 21) & 0x3FF) << 1)
    )
    return sign_extend(raw, 21)


def decode_instruction(word: int, pc: int = 0) -> str:
    word = u32(word)
    opcode = word & 0x7F
    rd = (word >> 7) & 0x1F
    funct3 = (word >> 12) & 0x7
    rs1 = (word >> 15) & 0x1F
    rs2 = (word >> 20) & 0x1F
    funct7 = (word >> 25) & 0x7F

    if opcode == OP_LUI:
        return f"lui {reg_name(rd)}, 0x{word >> 12:x}"
    if opcode == OP_AUIPC:
        return f"auipc {reg_name(rd)}, 0x{word >> 12:x}"
    if opcode == OP_JAL:
        return f"jal {reg_name(rd)}, {imm_j(word)}"
    if opcode == OP_JALR and funct3 == 0:
        return f"jalr {reg_name(rd)}, {imm_i(word)}({reg_name(rs1)})"
    if opcode == OP_BRANCH:
        for mnemonic, value in BRANCH_FUNCT3.items():
            if value == funct3:
                return f"{mnemonic} {reg_name(rs1)}, {reg_name(rs2)}, {imm_b(word)}"
        return f".word 0x{word:08x}"
    if opcode == OP_LOAD:
        for mnemonic, value in LOAD_FUNCT3.items():
            if value == funct3:
                return f"{mnemonic} {reg_name(rd)}, {imm_i(word)}({reg_name(rs1)})"
        return f".word 0x{word:08x}"
    if opcode == OP_STORE:
        for mnemonic, value in STORE_FUNCT3.items():
            if value == funct3:
                return f"{mnemonic} {reg_name(rs2)}, {imm_s(word)}({reg_name(rs1)})"
        return f".word 0x{word:08x}"
    if opcode == OP_IMM:
        if funct3 == 0b001:
            return f"slli {reg_name(rd)}, {reg_name(rs1)}, {rs2}"
        if funct3 == 0b101:
            mnemonic = "srai" if ((word >> 30) & 1) else "srli"
            return f"{mnemonic} {reg_name(rd)}, {reg_name(rs1)}, {rs2}"
        for mnemonic, value in IMM_FUNCT3.items():
            if value == funct3:
                return f"{mnemonic} {reg_name(rd)}, {reg_name(rs1)}, {imm_i(word)}"
        return f".word 0x{word:08x}"
    if opcode == OP_REG:
        key = (((funct7 >> 5) & 1), funct3)
        reg_decode = {
            (0, 0b000): "add",
            (1, 0b000): "sub",
            (0, 0b001): "sll",
            (0, 0b010): "slt",
            (0, 0b011): "sltu",
            (0, 0b100): "xor",
            (0, 0b101): "srl",
            (1, 0b101): "sra",
            (0, 0b110): "or",
            (0, 0b111): "and",
        }
        mnemonic = reg_decode.get(key)
        if mnemonic is not None:
            return f"{mnemonic} {reg_name(rd)}, {reg_name(rs1)}, {reg_name(rs2)}"
        return f".word 0x{word:08x}"
    if opcode == OP_FENCE:
        return "fence"
    if opcode == OP_SYSTEM:
        if word == 0x00000073:
            return "ecall"
        if word == 0x00100073:
            return "ebreak"
        return f".word 0x{word:08x}"
    if opcode == OP_CUSTOM0 and funct7 == XRYAN_F7:
        for mnemonic, value in XRYAN_FUNCT3.items():
            if value == funct3:
                if mnemonic == "square":
                    return f"square {reg_name(rd)}, {reg_name(rs1)}"
                return f"{mnemonic} {reg_name(rd)}, {reg_name(rs1)}, {reg_name(rs2)}"
        return f".word 0x{word:08x}"
    if opcode == OP_CUSTOM1 and funct7 == XRYAN_F7 and funct3 == 0:
        return f"div {reg_name(rd)}, {reg_name(rs1)}, {reg_name(rs2)}"
    return f".word 0x{word:08x}"


def disassemble_words(words: Sequence[int], *, base_address: int = 0, plain: bool = False) -> str:
    lines: list[str] = []
    for idx, word in enumerate(words):
        pc = base_address + idx * 4
        asm = decode_instruction(word, pc)
        if plain:
            lines.append(asm)
        else:
            lines.append(f"{pc:08x}: {word & MASK32:08x}    {asm}")
    return "\n".join(lines)


def words_to_hex(words: Iterable[int]) -> str:
    return "".join(f"{word & MASK32:08x}\n" for word in words)


def read_hex_words(text: str) -> list[int]:
    words: list[int] = []
    cursor = 0
    for raw_line in text.splitlines():
        line = _strip_comment(raw_line)
        if not line:
            continue
        for token in line.split():
            if token.startswith("@"):
                cursor = int(token[1:], 16)
                while len(words) < cursor:
                    words.append(0)
                continue
            value = int(token, 16 if not token.lower().startswith("0x") else 0)
            value &= MASK32
            if cursor == len(words):
                words.append(value)
            else:
                while len(words) < cursor:
                    words.append(0)
                words[cursor] = value
            cursor += 1
    return words


def words_to_binary(words: Iterable[int]) -> bytes:
    return b"".join((word & MASK32).to_bytes(4, "little") for word in words)


def read_binary_words(data: bytes) -> list[int]:
    if len(data) % 4 != 0:
        raise DisassemblerError("binary input length is not a multiple of 4 bytes")
    return [int.from_bytes(data[idx : idx + 4], "little") for idx in range(0, len(data), 4)]


def load_words_from_file(path: Path, fmt: str = "auto") -> list[int]:
    if fmt == "auto":
        suffix = path.suffix.lower()
        if suffix in {".s", ".asm"}:
            return assemble_file(path).words
        if suffix in {".bin", ".raw"}:
            fmt = "bin"
        else:
            fmt = "hex"
    if fmt == "asm":
        return assemble_file(path).words
    if fmt == "bin":
        return read_binary_words(path.read_bytes())
    if fmt == "hex":
        return read_hex_words(path.read_text(encoding="utf-8"))
    raise ValueError(f"unknown input format '{fmt}'")


def _signed_div_quotient(a: int, b: int) -> int:
    a_signed = s32(a)
    b_signed = s32(b)
    if b_signed == 0:
        return MASK32
    if a_signed == INT32_MIN and b_signed == -1:
        return 0x80000000
    q = abs(a_signed) // abs(b_signed)
    if (a_signed < 0) ^ (b_signed < 0):
        q = -q
    return u32(q)


def _signed_mul_low(a: int, b: int) -> int:
    return u32(s32(a) * s32(b))


def _signed_byte(value: int) -> int:
    return sign_extend(value & 0xFF, 8)


def _dot(a: int, b: int) -> int:
    total = 0
    for shift in (0, 8, 16, 24):
        total += _signed_byte(a >> shift) * _signed_byte(b >> shift)
    return u32(total)


class Emulator:
    """Simple architectural emulator for the RTL-supported RV32IXRyan subset."""

    def __init__(
        self,
        program_words: Sequence[int],
        *,
        base_address: int = 0,
        memory_size: int = 65536,
        halt_on_system: bool = True,
    ) -> None:
        if base_address % 4:
            raise EmulatorError("base address must be 4-byte aligned")
        self.program = [u32(word) for word in program_words]
        self.base_address = base_address
        self.pc = base_address
        self.regs = [0] * 32
        self.memory = bytearray(memory_size)
        self.halt_on_system = halt_on_system
        self.halted = False
        self.halt_reason = ""
        self.instructions = 0
        self.cycles = 0

    def set_reg(self, reg: int, value: int) -> None:
        if reg != 0:
            self.regs[reg] = u32(value)
        self.regs[0] = 0

    def _fetch(self) -> int | None:
        if self.pc % 4:
            raise EmulatorError(f"misaligned pc 0x{self.pc:08x}")
        idx = (self.pc - self.base_address) // 4
        if idx < 0 or idx >= len(self.program):
            self.halted = True
            self.halt_reason = f"pc 0x{self.pc:08x} outside loaded program"
            return None
        return self.program[idx]

    def _check_mem(self, addr: int, size: int) -> None:
        if addr < 0 or addr + size > len(self.memory):
            raise EmulatorError(f"memory access 0x{addr:08x}+{size} outside data memory")

    def _load(self, addr: int, size: int, unsigned: bool) -> int:
        self._check_mem(addr, size)
        raw = int.from_bytes(self.memory[addr : addr + size], "little")
        if unsigned or size == 4:
            return u32(raw)
        return u32(sign_extend(raw, size * 8))

    def _store(self, addr: int, size: int, value: int) -> None:
        self._check_mem(addr, size)
        self.memory[addr : addr + size] = u32(value).to_bytes(4, "little")[:size]

    def step(self) -> StepTrace | None:
        if self.halted:
            return None

        word = self._fetch()
        if word is None:
            return None

        pc = self.pc
        before = self.regs.copy()
        opcode = word & 0x7F
        rd = (word >> 7) & 0x1F
        funct3 = (word >> 12) & 0x7
        rs1 = (word >> 15) & 0x1F
        rs2 = (word >> 20) & 0x1F
        funct7 = (word >> 25) & 0x7F
        next_pc = u32(pc + 4)
        extra_cycles = 1

        def write_rd(value: int) -> None:
            if rd != 0:
                self.regs[rd] = u32(value)

        a = self.regs[rs1]
        b = self.regs[rs2]

        if opcode == OP_LUI:
            write_rd(imm_u(word))
        elif opcode == OP_AUIPC:
            write_rd(pc + imm_u(word))
        elif opcode == OP_JAL:
            write_rd(pc + 4)
            next_pc = u32(pc + imm_j(word))
        elif opcode == OP_JALR and funct3 == 0:
            write_rd(pc + 4)
            next_pc = u32((a + imm_i(word)) & ~1)
        elif opcode == OP_BRANCH:
            offset = imm_b(word)
            taken = False
            if funct3 == BRANCH_FUNCT3["beq"]:
                taken = a == b
            elif funct3 == BRANCH_FUNCT3["bne"]:
                taken = a != b
            elif funct3 == BRANCH_FUNCT3["blt"]:
                taken = s32(a) < s32(b)
            elif funct3 == BRANCH_FUNCT3["bge"]:
                taken = s32(a) >= s32(b)
            elif funct3 == BRANCH_FUNCT3["bltu"]:
                taken = a < b
            elif funct3 == BRANCH_FUNCT3["bgeu"]:
                taken = a >= b
            else:
                raise EmulatorError(f"illegal branch funct3 {funct3:03b} at 0x{pc:08x}")
            if taken:
                next_pc = u32(pc + offset)
        elif opcode == OP_LOAD:
            addr = u32(a + imm_i(word))
            if funct3 == LOAD_FUNCT3["lb"]:
                write_rd(self._load(addr, 1, False))
            elif funct3 == LOAD_FUNCT3["lh"]:
                write_rd(self._load(addr, 2, False))
            elif funct3 == LOAD_FUNCT3["lw"]:
                write_rd(self._load(addr, 4, False))
            elif funct3 == LOAD_FUNCT3["lbu"]:
                write_rd(self._load(addr, 1, True))
            elif funct3 == LOAD_FUNCT3["lhu"]:
                write_rd(self._load(addr, 2, True))
            else:
                raise EmulatorError(f"illegal load funct3 {funct3:03b} at 0x{pc:08x}")
        elif opcode == OP_STORE:
            addr = u32(a + imm_s(word))
            if funct3 == STORE_FUNCT3["sb"]:
                self._store(addr, 1, b)
            elif funct3 == STORE_FUNCT3["sh"]:
                self._store(addr, 2, b)
            elif funct3 == STORE_FUNCT3["sw"]:
                self._store(addr, 4, b)
            else:
                raise EmulatorError(f"illegal store funct3 {funct3:03b} at 0x{pc:08x}")
        elif opcode == OP_IMM:
            imm = imm_i(word)
            if funct3 == IMM_FUNCT3["addi"]:
                write_rd(a + imm)
            elif funct3 == IMM_FUNCT3["slti"]:
                write_rd(1 if s32(a) < imm else 0)
            elif funct3 == IMM_FUNCT3["sltiu"]:
                write_rd(1 if a < u32(imm) else 0)
            elif funct3 == IMM_FUNCT3["xori"]:
                write_rd(a ^ u32(imm))
            elif funct3 == IMM_FUNCT3["ori"]:
                write_rd(a | u32(imm))
            elif funct3 == IMM_FUNCT3["andi"]:
                write_rd(a & u32(imm))
            elif funct3 == 0b001:
                write_rd(a << rs2)
            elif funct3 == 0b101:
                shamt = rs2
                if (funct7 >> 5) & 1:
                    write_rd(s32(a) >> shamt)
                else:
                    write_rd(a >> shamt)
            else:
                raise EmulatorError(f"illegal immediate funct3 {funct3:03b} at 0x{pc:08x}")
        elif opcode == OP_REG:
            key = (((funct7 >> 5) & 1), funct3)
            if key == (0, 0b000):
                write_rd(a + b)
            elif key == (1, 0b000):
                write_rd(a - b)
            elif key == (0, 0b001):
                write_rd(a << (b & 0x1F))
            elif key == (0, 0b010):
                write_rd(1 if s32(a) < s32(b) else 0)
            elif key == (0, 0b011):
                write_rd(1 if a < b else 0)
            elif key == (0, 0b100):
                write_rd(a ^ b)
            elif key == (0, 0b101):
                write_rd(a >> (b & 0x1F))
            elif key == (1, 0b101):
                write_rd(s32(a) >> (b & 0x1F))
            elif key == (0, 0b110):
                write_rd(a | b)
            elif key == (0, 0b111):
                write_rd(a & b)
            else:
                raise EmulatorError(f"illegal register op at 0x{pc:08x}")
        elif opcode == OP_CUSTOM0 and funct7 == XRYAN_F7:
            if funct3 == XRYAN_FUNCT3["max"]:
                write_rd(a if s32(a) > s32(b) else b)
            elif funct3 == XRYAN_FUNCT3["min"]:
                write_rd(a if s32(a) < s32(b) else b)
            elif funct3 == XRYAN_FUNCT3["mul"]:
                write_rd(_signed_mul_low(a, b))
            elif funct3 == XRYAN_FUNCT3["square"]:
                write_rd(_signed_mul_low(a, a))
            elif funct3 == XRYAN_FUNCT3["dot"]:
                write_rd(_dot(a, b))
            else:
                raise EmulatorError(f"illegal XRyan funct3 {funct3:03b} at 0x{pc:08x}")
        elif opcode == OP_CUSTOM1 and funct7 == XRYAN_F7 and funct3 == 0:
            write_rd(_signed_div_quotient(a, b))
            extra_cycles = 32
        elif opcode == OP_FENCE:
            pass
        elif opcode == OP_SYSTEM:
            if self.halt_on_system and word in {0x00000073, 0x00100073}:
                self.halted = True
                self.halt_reason = decode_instruction(word, pc)
            # The RTL treats SYSTEM as NOP-like, so no architectural writeback.
        else:
            raise EmulatorError(f"illegal instruction 0x{word:08x} at 0x{pc:08x}")

        self.regs[0] = 0
        self.pc = next_pc
        self.instructions += 1
        self.cycles += extra_cycles
        changes = {
            reg_name(idx): self.regs[idx]
            for idx, (old, new) in enumerate(zip(before, self.regs, strict=True))
            if old != new
        }
        return StepTrace(
            pc=pc,
            word=word,
            asm=decode_instruction(word, pc),
            next_pc=next_pc,
            changes=changes,
        )

    def run(self, *, max_steps: int = 100000, trace: bool = False) -> list[StepTrace]:
        traces: list[StepTrace] = []
        while not self.halted and self.instructions < max_steps:
            step = self.step()
            if step is None:
                break
            if trace:
                traces.append(step)
        if not self.halted and self.instructions >= max_steps:
            self.halted = True
            self.halt_reason = f"max steps reached ({max_steps})"
        return traces

    def nonzero_regs(self) -> dict[str, int]:
        return {reg_name(idx): value for idx, value in enumerate(self.regs) if value != 0}


def parse_int_arg(text: str) -> int:
    return int(text.replace("_", ""), 0)


def _write_text_or_stdout(text: str, output: str | None) -> None:
    if output is None or output == "-":
        print(text, end="" if text.endswith("\n") else "\n")
    else:
        Path(output).write_text(text, encoding="utf-8")


def assembler_main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Assemble RV32IXRyan assembly.")
    parser.add_argument("input", type=Path, help="input .s/.asm file")
    parser.add_argument("-o", "--output", default="program.hex", help="output path or '-'")
    parser.add_argument(
        "--format",
        choices=("hex", "bin"),
        default="hex",
        help="output format; hex is suitable for instr_mem.sv $readmemh",
    )
    parser.add_argument("--base", type=parse_int_arg, default=0, help="base address")
    parser.add_argument("--listing", type=Path, help="optional disassembly listing path")
    args = parser.parse_args(argv)

    program = assemble_file(args.input, base_address=args.base)
    if args.format == "hex":
        _write_text_or_stdout(words_to_hex(program.words), args.output)
    else:
        data = words_to_binary(program.words)
        if args.output == "-":
            sys.stdout.buffer.write(data)
        else:
            Path(args.output).write_bytes(data)
    if args.listing:
        args.listing.write_text(
            disassemble_words(program.words, base_address=args.base) + "\n",
            encoding="utf-8",
        )
    return 0


def disassembler_main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Disassemble RV32IXRyan hex or binary.")
    parser.add_argument("input", type=Path, help="input .hex/.bin file")
    parser.add_argument("-o", "--output", help="output path or '-'")
    parser.add_argument("--format", choices=("auto", "hex", "bin"), default="auto")
    parser.add_argument("--base", type=parse_int_arg, default=0, help="base address")
    parser.add_argument("--plain", action="store_true", help="print only assembly")
    args = parser.parse_args(argv)

    words = load_words_from_file(args.input, args.format)
    text = disassemble_words(words, base_address=args.base, plain=args.plain) + "\n"
    _write_text_or_stdout(text, args.output)
    return 0


def binary_generator_main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Generate program.hex and/or raw little-endian binary from RV32IXRyan assembly."
    )
    parser.add_argument("input", type=Path, help="input .s/.asm file")
    parser.add_argument("--hex", dest="hex_path", type=Path, default=Path("program.hex"))
    parser.add_argument("--bin", dest="bin_path", type=Path)
    parser.add_argument("--listing", type=Path)
    parser.add_argument("--base", type=parse_int_arg, default=0, help="base address")
    args = parser.parse_args(argv)

    program = assemble_file(args.input, base_address=args.base)
    if args.hex_path:
        args.hex_path.write_text(words_to_hex(program.words), encoding="utf-8")
    if args.bin_path:
        args.bin_path.write_bytes(words_to_binary(program.words))
    if args.listing:
        args.listing.write_text(
            disassemble_words(program.words, base_address=args.base) + "\n",
            encoding="utf-8",
        )
    print(f"generated {len(program.words)} word(s)")
    return 0


def emulator_main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Run the RV32IXRyan architectural emulator.")
    parser.add_argument("program", type=Path, help="input .s/.asm/.hex/.bin program")
    parser.add_argument("--format", choices=("auto", "asm", "hex", "bin"), default="auto")
    parser.add_argument("--base", type=parse_int_arg, default=0, help="program base address")
    parser.add_argument("--memory-size", type=parse_int_arg, default=65536)
    parser.add_argument("--max-steps", type=parse_int_arg, default=100000)
    parser.add_argument("--trace", action="store_true")
    parser.add_argument("--no-halt-on-system", action="store_true")
    parser.add_argument(
        "--set-reg",
        action="append",
        default=[],
        metavar="REG=VALUE",
        help="initialize a register before running; may be repeated",
    )
    parser.add_argument(
        "--dump-memory",
        action="append",
        default=[],
        metavar="ADDR:LEN",
        help="dump data memory range after running; may be repeated",
    )
    args = parser.parse_args(argv)

    if args.format == "asm":
        words = assemble_file(args.program, base_address=args.base).words
    else:
        words = load_words_from_file(args.program, args.format)
    emu = Emulator(
        words,
        base_address=args.base,
        memory_size=args.memory_size,
        halt_on_system=not args.no_halt_on_system,
    )
    for assignment in args.set_reg:
        if "=" not in assignment:
            raise EmulatorError(f"--set-reg must look like REG=VALUE: '{assignment}'")
        reg_text, value_text = assignment.split("=", 1)
        emu.set_reg(parse_reg(reg_text), parse_int_arg(value_text))

    traces = emu.run(max_steps=args.max_steps, trace=args.trace)
    for item in traces:
        changes = ", ".join(f"{name}=0x{value:08x}" for name, value in item.changes.items())
        suffix = f"    {changes}" if changes else ""
        print(f"{item.pc:08x}: {item.word:08x}    {item.asm}{suffix}")

    print(
        f"halted: {emu.halt_reason or 'not halted'}; "
        f"instructions={emu.instructions}; cycles={emu.cycles}; pc=0x{emu.pc:08x}"
    )
    if emu.nonzero_regs():
        print("registers:")
        for name, value in emu.nonzero_regs().items():
            print(f"  {name:>3} = 0x{value:08x} ({s32(value)})")

    for request in args.dump_memory:
        if ":" not in request:
            raise EmulatorError(f"--dump-memory must look like ADDR:LEN: '{request}'")
        addr_text, length_text = request.split(":", 1)
        addr = parse_int_arg(addr_text)
        length = parse_int_arg(length_text)
        emu._check_mem(addr, length)
        data = emu.memory[addr : addr + length]
        print(f"memory[0x{addr:08x}:0x{addr + length:08x}] = {data.hex()}")
    return 0


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="RV32IXRyan tool suite")
    subparsers = parser.add_subparsers(dest="command", required=True)
    subparsers.add_parser("asm", help="assemble").set_defaults(func=assembler_main)
    subparsers.add_parser("disasm", help="disassemble").set_defaults(func=disassembler_main)
    subparsers.add_parser("bin", help="generate hex/bin artifacts").set_defaults(
        func=binary_generator_main
    )
    subparsers.add_parser("emu", help="emulate").set_defaults(func=emulator_main)
    args, rest = parser.parse_known_args(argv)
    return args.func(rest)


if __name__ == "__main__":
    raise SystemExit(main())
