#!/usr/bin/env python3
# Ryan_ISA
# File: scripts/run_random_tests.py
# Author: Ryan Cleary
# Copyright (c) 2026 Ryan Cleary
# License: MIT; see LICENSE.
#
# Purpose:
#   Run random programs on the RTL CPU and the Python emulator, and compare
#   the PC, instruction, registers and next PC after every instruction.
#   Called by scripts/run_random_tests.sh, which builds the simulator first.

import argparse
import random
import subprocess
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from tools.rv32ixryan import Emulator, assemble_source, words_to_hex  # noqa: E402

SIMULATOR = ROOT / "obj_dir/tb_lockstep/Vtb_lockstep"
PROGRAM = ROOT / "logs/random_program.hex"  # must match tb/tb_lockstep.sv

REG_OPS = ("add sub sll slt sltu xor srl sra or and "
           "max min mul dot div").split()
IMM_OPS = "addi slti sltiu xori ori andi".split()
SHIFT_OPS = "slli srli srai".split()
LOADS = "lb lh lw lbu lhu".split()
STORES = "sb sh sw".split()
BRANCHES = "beq bne blt bge bltu bgeu".split()
EXPECTED = set(REG_OPS + IMM_OPS + SHIFT_OPS + LOADS + STORES + BRANCHES
               + "square lui auipc jal jalr fence ebreak".split())

# Values that tend to expose sign, overflow and carry bugs.
CORNERS = (0, 1, 2, 3, 0xffffffff, 0xfffffffe, 0x80000000, 0x80000001,
           0x7fffffff, 0x80808080, 0x7f7f7f7f, 0xff, 0x8000, 0xffff8000)
DATA_BASE = 0x1000  # x30 always holds this; x31 is the jalr target


def random_program(seed, length):
    """Every branch and jump goes forward, so each program must finish."""
    rng = random.Random(seed)
    lines = []

    def reg():
        return f"x{rng.randrange(30)}"

    def value():
        return rng.choice(CORNERS) if rng.random() < 0.5 else rng.getrandbits(32)

    def offset():
        return rng.randrange(-64, 64)

    for i in range(1, 30):
        lines.append(f"li x{i}, {value()}")
    lines.append(f"li x30, {DATA_BASE}")
    for k in range(length):
        pick = rng.random()
        if pick < 0.45:
            lines.append(f"{rng.choice(REG_OPS)} {reg()}, {reg()}, {reg()}")
        elif pick < 0.50:
            lines.append(f"square {reg()}, {reg()}")
        elif pick < 0.60:
            lines.append(f"{rng.choice(IMM_OPS)} {reg()}, {reg()}, {rng.randrange(-2048, 2048)}")
        elif pick < 0.66:
            lines.append(f"{rng.choice(SHIFT_OPS)} {reg()}, {reg()}, {rng.randrange(32)}")
        elif pick < 0.72:
            lines.append(f"{rng.choice(('lui', 'auipc'))} {reg()}, {rng.getrandbits(20)}")
        elif pick < 0.80:
            lines.append(f"{rng.choice(STORES)} {reg()}, {offset()}(x30)")
        elif pick < 0.88:
            lines.append(f"{rng.choice(LOADS)} {reg()}, {offset()}(x30)")
        elif pick < 0.95:
            lines += [f"{rng.choice(BRANCHES)} {reg()}, {reg()}, L{k}",
                      f"addi {reg()}, {reg()}, 1",
                      f"div {reg()}, {reg()}, {reg()}", f"L{k}:"]
        elif pick < 0.97:
            lines += [f"jal {reg()}, L{k}", f"addi {reg()}, x0, 5", f"L{k}:"]
        elif pick < 0.99:
            # The odd target checks that jalr clears bit 0.
            lines += [f"li x31, L{k}+{rng.randrange(2)}", f"jalr {reg()}, 0(x31)",
                      f"addi {reg()}, x0, 5", f"L{k}:"]
        else:
            lines.append(rng.choice((f"li {reg()}, {value()}", "fence")))
    # Read back all memory the stores can reach (offsets -64 to 66).
    lines += [f"lw x1, {o}(x30)" for o in range(-64, 68, 4)]
    lines.append("ebreak")
    return "\n".join(lines)


def run_rtl(words):
    PROGRAM.write_text(words_to_hex(words))
    result = subprocess.run([str(SIMULATOR)], cwd=ROOT, capture_output=True,
                            text=True, timeout=60)
    steps = [line.split()[1:] for line in result.stdout.splitlines()
             if line.startswith("STEP ")]
    if result.returncode != 0:
        print(result.stdout[-500:] + result.stderr[-500:])
    return steps, result.returncode == 0


def compare(words, coverage):
    """Return (instructions checked, error message or None)."""
    steps, finished = run_rtl(words)
    emulator = Emulator(words)
    rtl_regs = [0] * 32
    for count, (pc, word, we, rd, data, next_pc, illegal) in enumerate(steps, 1):
        if emulator.halted:
            return count, "RTL kept running after the emulator stopped"
        expected = emulator.step()
        coverage[expected.asm.split()[0]] += 1
        if we == "1" and rd != "0":
            rtl_regs[int(rd)] = int(data, 16)
        problem = None
        if (int(pc, 16), int(word, 16)) != (expected.pc, expected.word):
            problem = f"fetched {word} at pc {pc}"
        elif rtl_regs != emulator.regs:
            r = next(i for i in range(32) if rtl_regs[i] != emulator.regs[i])
            problem = f"x{r} is {rtl_regs[r]:08x}, expected {emulator.regs[r]:08x}"
        elif illegal != "0":
            problem = "legal instruction flagged as illegal"
        elif not emulator.halted and int(next_pc, 16) != expected.next_pc:
            problem = f"next pc is {next_pc}, expected {expected.next_pc:08x}"
        if problem:
            return count, f"step {count}, pc {expected.pc:08x}, {expected.asm}: {problem}"
    if not finished or not emulator.halted:
        return len(steps), "program did not reach ebreak on both models"
    return len(steps), None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--programs", type=int, default=30)
    parser.add_argument("--first-seed", type=int, default=0)
    parser.add_argument("--length", type=int, default=700)
    args = parser.parse_args()
    if args.programs < 1 or not 1 <= args.length <= 1200:
        parser.error("need at least one program and a length of 1 to 1200")

    coverage, total = Counter(), 0
    for seed in range(args.first_seed, args.first_seed + args.programs):
        words = assemble_source(random_program(seed, args.length)).words
        count, error = compare(words, coverage)
        total += count
        if error:
            print(f"FAIL random_tests seed {seed}: {error}")
            print(f"Rerun: scripts/run_random_tests.sh --first-seed {seed} "
                  f"--programs 1 --length {args.length}")
            return 1
    missing = EXPECTED - set(coverage)
    if missing:
        print(f"Note: not exercised by these programs: {', '.join(sorted(missing))}")
        if args.programs >= 30 and args.length >= 700:
            print("FAIL random_tests: incomplete instruction coverage")
            return 1
    print(f"PASS random_tests: {args.programs} programs, {total} instructions, "
          f"{len(coverage)} instruction types, 0 mismatches")
    return 0


if __name__ == "__main__":
    sys.exit(main())
