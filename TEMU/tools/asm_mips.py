#!/usr/bin/env python3
"""
Lightweight MIPS32 (MiniMIPS32_Lite, Group 10) assembler for TEMU.
Generates little-endian inst.bin (.text @ 0x80000000) and data.bin (.data @ 0x80010000).
Supports all 17 Group-10 instructions + and, nop, li, HIT_GOOD_TRAP, labels, .text/.data/.word/.byte.
"""

import re
import struct
import sys
from pathlib import Path

TEXT_BASE = 0x80000000
DATA_BASE = 0x80010000

REG_MAP = {
    "$zero": 0, "$at": 1, "$v0": 2, "$v1": 3,
    "$a0": 4, "$a1": 5, "$a2": 6, "$a3": 7,
    "$t0": 8, "$t1": 9, "$t2": 10, "$t3": 11,
    "$t4": 12, "$t5": 13, "$t6": 14, "$t7": 15,
    "$s0": 16, "$s1": 17, "$s2": 18, "$s3": 19,
    "$s4": 20, "$s5": 21, "$s6": 22, "$s7": 23,
    "$t8": 24, "$t9": 25, "$k0": 26, "$k1": 27,
    "$gp": 28, "$sp": 29, "$fp": 30, "$ra": 31,
}
for _i in range(32):
    REG_MAP[f"${_i}"] = _i


def parse_reg(tok: str) -> int:
    tok = tok.strip()
    if tok not in REG_MAP:
        raise ValueError(f"Unknown register: {tok}")
    return REG_MAP[tok]


def parse_int(tok: str) -> int:
    return int(tok.strip(), 0)


def parse_mem_operand(tok: str):
    m = re.match(r"^\s*([+-]?(?:0x[0-9a-fA-F]+|\d+))\s*\(\s*(\$[a-zA-Z0-9]+)\s*\)\s*$", tok)
    if not m:
        raise ValueError(f"Invalid memory operand: {tok}")
    return parse_int(m.group(1)), parse_reg(m.group(2))


def enc_r(rs: int, rt: int, rd: int, sa: int, func: int) -> int:
    return ((rs & 0x1F) << 21) | ((rt & 0x1F) << 16) | ((rd & 0x1F) << 11) | ((sa & 0x1F) << 6) | (func & 0x3F)


def enc_i(op: int, rs: int, rt: int, imm: int) -> int:
    return ((op & 0x3F) << 26) | ((rs & 0x1F) << 21) | ((rt & 0x1F) << 16) | (imm & 0xFFFF)


def assemble(src_text: str):
    section = ".text"
    text_items = []  # list of (pc, op, args_str)
    data_bytes = bytearray()
    labels = {}
    text_pc = TEXT_BASE
    data_pc = DATA_BASE

    # Pass 1: parse lines, expand pseudo-instructions, collect labels
    for raw_line in src_text.splitlines():
        line = raw_line.split("#", 1)[0].strip()
        if not line or line.startswith("#include"):
            continue

        # Handle labels on the same line
        while ":" in line:
            lbl, rest = line.split(":", 1)
            lbl = lbl.strip()
            if not re.match(r"^[A-Za-z_][A-Za-z0-9_]*$", lbl):
                break
            labels[lbl] = text_pc if section == ".text" else data_pc
            line = rest.strip()
            if not line:
                break
        if not line:
            continue

        parts = line.split(None, 1)
        mnem = parts[0]
        args = parts[1].strip() if len(parts) > 1 else ""

        if mnem in (".set", ".globl", ".global"):
            continue
        if mnem == ".text":
            section = ".text"
            continue
        if mnem == ".data":
            section = ".data"
            continue

        if section == ".data":
            if mnem == ".word":
                for item in args.split(","):
                    val = parse_int(item) & 0xFFFFFFFF
                    data_bytes += struct.pack("<I", val)
                    data_pc += 4
            elif mnem == ".byte":
                for item in args.split(","):
                    val = parse_int(item) & 0xFF
                    data_bytes += struct.pack("<B", val)
                    data_pc += 1
            else:
                raise ValueError(f"Unsupported .data directive: {line}")
            continue

        # .text section
        if mnem == "HIT_GOOD_TRAP":
            text_items.append((text_pc, ".word", "0x4a000000"))
            text_pc += 4
        elif mnem == "nop":
            text_items.append((text_pc, "sll", "$zero, $zero, 0"))
            text_pc += 4
        elif mnem == "li":
            ops = [x.strip() for x in args.split(",")]
            reg = ops[0]
            imm = parse_int(ops[1]) & 0xFFFFFFFF
            upper = (imm >> 16) & 0xFFFF
            lower = imm & 0xFFFF
            if upper != 0:
                text_items.append((text_pc, "lui", f"{reg}, {hex(upper)}"))
                text_pc += 4
                if lower != 0:
                    text_items.append((text_pc, "ori", f"{reg}, {reg}, {hex(lower)}"))
                    text_pc += 4
            else:
                text_items.append((text_pc, "ori", f"{reg}, $zero, {hex(lower)}"))
                text_pc += 4
        else:
            text_items.append((text_pc, mnem, args))
            text_pc += 4

    # Pass 2: encode instructions
    inst_bytes = bytearray()
    for pc, mnem, args in text_items:
        ops = [x.strip() for x in args.split(",")] if args else []
        if mnem == ".word":
            word = parse_int(ops[0]) & 0xFFFFFFFF
        elif mnem == "sll":
            rd, rt, sa = parse_reg(ops[0]), parse_reg(ops[1]), parse_int(ops[2])
            word = enc_r(0, rt, rd, sa, 0x00)
        elif mnem == "srlv":
            rd, rt, rs = parse_reg(ops[0]), parse_reg(ops[1]), parse_reg(ops[2])
            word = enc_r(rs, rt, rd, 0, 0x06)
        elif mnem == "addu":
            rd, rs, rt = parse_reg(ops[0]), parse_reg(ops[1]), parse_reg(ops[2])
            word = enc_r(rs, rt, rd, 0, 0x21)
        elif mnem == "sub":
            rd, rs, rt = parse_reg(ops[0]), parse_reg(ops[1]), parse_reg(ops[2])
            word = enc_r(rs, rt, rd, 0, 0x22)
        elif mnem == "and":
            rd, rs, rt = parse_reg(ops[0]), parse_reg(ops[1]), parse_reg(ops[2])
            word = enc_r(rs, rt, rd, 0, 0x24)
        elif mnem == "or":
            rd, rs, rt = parse_reg(ops[0]), parse_reg(ops[1]), parse_reg(ops[2])
            word = enc_r(rs, rt, rd, 0, 0x25)
        elif mnem == "xor":
            rd, rs, rt = parse_reg(ops[0]), parse_reg(ops[1]), parse_reg(ops[2])
            word = enc_r(rs, rt, rd, 0, 0x26)
        elif mnem == "lui":
            rt, imm = parse_reg(ops[0]), parse_int(ops[1])
            word = enc_i(0x0F, 0, rt, imm)
        elif mnem == "ori":
            rt, rs, imm = parse_reg(ops[0]), parse_reg(ops[1]), parse_int(ops[2])
            word = enc_i(0x0D, rs, rt, imm)
        elif mnem == "andi":
            rt, rs, imm = parse_reg(ops[0]), parse_reg(ops[1]), parse_int(ops[2])
            word = enc_i(0x0C, rs, rt, imm)
        elif mnem == "addiu":
            rt, rs, imm = parse_reg(ops[0]), parse_reg(ops[1]), parse_int(ops[2])
            word = enc_i(0x09, rs, rt, imm)
        elif mnem in ("lw", "lb", "sw", "sb"):
            op_map = {"lb": 0x20, "lw": 0x23, "sb": 0x28, "sw": 0x2B}
            rt = parse_reg(ops[0])
            off, rs = parse_mem_operand(ops[1])
            word = enc_i(op_map[mnem], rs, rt, off)
        elif mnem in ("beq", "bne"):
            op_code = 0x04 if mnem == "beq" else 0x05
            rs, rt = parse_reg(ops[0]), parse_reg(ops[1])
            target = ops[2]
            if target in labels:
                off = (labels[target] - (pc + 4)) >> 2
            else:
                off = parse_int(target)
            word = enc_i(op_code, rs, rt, off)
        elif mnem == "bltz":
            rs = parse_reg(ops[0])
            target = ops[1]
            if target in labels:
                off = (labels[target] - (pc + 4)) >> 2
            else:
                off = parse_int(target)
            word = enc_i(0x01, rs, 0x00, off)
        else:
            raise ValueError(f"Unsupported instruction at 0x{pc:08x}: {mnem} {args}")

        inst_bytes += struct.pack("<I", word)

    return bytes(inst_bytes), bytes(data_bytes)


def main():
    if len(sys.argv) < 2:
        print("Usage: python asm_mips.py <input.S> [output_dir]")
        sys.exit(1)
    src_path = Path(sys.argv[1])
    out_dir = Path(sys.argv[2]) if len(sys.argv) > 2 else Path(".")
    inst_bin, data_bin = assemble(src_path.read_text(encoding="utf-8"))
    (out_dir / "inst.bin").write_bytes(inst_bin)
    (out_dir / "data.bin").write_bytes(data_bin)
    print(f"Assembled {src_path.name}: inst.bin ({len(inst_bin)} B), data.bin ({len(data_bin)} B)")


if __name__ == "__main__":
    main()
