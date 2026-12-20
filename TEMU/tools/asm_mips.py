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
            elif mnem == ".asciz":
                s_val = bytes(args.strip().strip('"'), "utf-8").decode("unicode_escape").encode("latin1") + b"\x00"
                data_bytes += s_val
                data_pc += len(s_val)
            elif mnem == ".p2align":
                align = 1 << parse_int(args)
                pad = (align - (len(data_bytes) % align)) % align
                data_bytes += b"\x00" * pad
                data_pc += pad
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
        elif mnem == "b":
            text_items.append((text_pc, "beq", f"$zero, $zero, {args}"))
            text_pc += 4
        elif mnem == "beqz":
            ops = [x.strip() for x in args.split(",")]
            text_items.append((text_pc, "beq", f"{ops[0]}, $zero, {ops[1]}"))
            text_pc += 4
        elif mnem == "bnez":
            ops = [x.strip() for x in args.split(",")]
            text_items.append((text_pc, "bne", f"{ops[0]}, $zero, {ops[1]}"))
            text_pc += 4
        elif mnem == "la":
            ops = [x.strip() for x in args.split(",")]
            text_items.append((text_pc, "la_hi", f"{ops[0]}, {ops[1]}"))
            text_pc += 4
            text_items.append((text_pc, "la_lo", f"{ops[0]}, {ops[1]}"))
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
        elif mnem == "la_hi":
            rt = parse_reg(ops[0])
            addr = labels[ops[1]]
            word = enc_i(0x0F, 0, rt, (addr >> 16) & 0xFFFF)
        elif mnem == "la_lo":
            rt = parse_reg(ops[0])
            addr = labels[ops[1]]
            word = enc_i(0x0D, rt, rt, addr & 0xFFFF)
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


REG_NAMES = [
    "$zero", "$at", "$v0", "$v1", "$a0", "$a1", "$a2", "$a3",
    "$t0", "$t1", "$t2", "$t3", "$t4", "$t5", "$t6", "$t7",
    "$s0", "$s1", "$s2", "$s3", "$s4", "$s5", "$s6", "$s7",
    "$t8", "$t9", "$k0", "$k1", "$gp", "$sp", "$fp", "$ra",
]


def disasm_word(word: int, pc: int) -> str:
    if word == 0x00000000:
        return "nop"
    if word == 0x4A000000:
        return "HIT_GOOD_TRAP"
    op = (word >> 26) & 0x3F
    rs = (word >> 21) & 0x1F
    rt = (word >> 16) & 0x1F
    rd = (word >> 11) & 0x1F
    sa = (word >> 6) & 0x1F
    func = word & 0x3F
    imm = word & 0xFFFF
    simm = imm - 0x10000 if (imm & 0x8000) else imm

    if op == 0x00:
        if func == 0x00:
            return f"sll   {REG_NAMES[rd]}, {REG_NAMES[rt]}, {sa}"
        if func == 0x06:
            return f"srlv  {REG_NAMES[rd]}, {REG_NAMES[rt]}, {REG_NAMES[rs]}"
        if func == 0x21:
            return f"addu  {REG_NAMES[rd]}, {REG_NAMES[rs]}, {REG_NAMES[rt]}"
        if func == 0x22:
            return f"sub   {REG_NAMES[rd]}, {REG_NAMES[rs]}, {REG_NAMES[rt]}"
        if func == 0x24:
            return f"and   {REG_NAMES[rd]}, {REG_NAMES[rs]}, {REG_NAMES[rt]}"
        if func == 0x25:
            return f"or    {REG_NAMES[rd]}, {REG_NAMES[rs]}, {REG_NAMES[rt]}"
        if func == 0x26:
            return f"xor   {REG_NAMES[rd]}, {REG_NAMES[rs]}, {REG_NAMES[rt]}"
    elif op == 0x01 and rt == 0x00:
        target = (pc + 4 + (simm << 2)) & 0xFFFFFFFF
        return f"bltz  {REG_NAMES[rs]}, 0x{target:08x}"
    elif op == 0x04:
        target = (pc + 4 + (simm << 2)) & 0xFFFFFFFF
        return f"beq   {REG_NAMES[rs]}, {REG_NAMES[rt]}, 0x{target:08x}"
    elif op == 0x05:
        target = (pc + 4 + (simm << 2)) & 0xFFFFFFFF
        return f"bne   {REG_NAMES[rs]}, {REG_NAMES[rt]}, 0x{target:08x}"
    elif op == 0x09:
        return f"addiu {REG_NAMES[rt]}, {REG_NAMES[rs]}, {simm}"
    elif op == 0x0C:
        return f"andi  {REG_NAMES[rt]}, {REG_NAMES[rs]}, 0x{imm:04x}"
    elif op == 0x0D:
        return f"ori   {REG_NAMES[rt]}, {REG_NAMES[rs]}, 0x{imm:04x}"
    elif op == 0x0F:
        return f"lui   {REG_NAMES[rt]}, 0x{imm:04x}"
    elif op == 0x20:
        return f"lb    {REG_NAMES[rt]}, {simm}({REG_NAMES[rs]})"
    elif op == 0x23:
        return f"lw    {REG_NAMES[rt]}, {simm}({REG_NAMES[rs]})"
    elif op == 0x28:
        return f"sb    {REG_NAMES[rt]}, {simm}({REG_NAMES[rs]})"
    elif op == 0x2B:
        return f"sw    {REG_NAMES[rt]}, {simm}({REG_NAMES[rs]})"
    return f".word 0x{word:08x}"


def bin_to_coe(raw: bytes) -> str:
    padded = raw + b"\x00" * ((4 - (len(raw) % 4)) % 4)
    if not padded:
        padded = b"\x00\x00\x00\x00"
    lines = [
        "memory_initialization_radix = 16;",
        "memory_initialization_vector =",
    ]
    for i in range(0, len(padded), 4):
        b0, b1, b2, b3 = padded[i:i + 4]
        lines.append(f"{b0:02x}{b1:02x}{b2:02x}{b3:02x}")
    return "\n".join(lines) + ";\n"


def main():
    args = [a for a in sys.argv[1:] if a != "--coe"]
    emit_coe = "--coe" in sys.argv[1:]
    if len(args) < 1:
        print("Usage: python asm_mips.py <input.S> [output_dir] [--coe]")
        sys.exit(1)
    src_path = Path(args[0])
    out_dir = Path(args[1]) if len(args) > 1 else Path(".")
    out_dir.mkdir(parents=True, exist_ok=True)
    inst_bin, data_bin = assemble(src_path.read_text(encoding="utf-8"))
    (out_dir / "inst.bin").write_bytes(inst_bin)
    (out_dir / "data.bin").write_bytes(data_bin)
    if emit_coe:
        (out_dir / "inst_rom.coe").write_text(bin_to_coe(inst_bin), encoding="utf-8")
        (out_dir / "data_ram.coe").write_text(bin_to_coe(data_bin), encoding="utf-8")
    print(f"Assembled {src_path.name}: inst.bin ({len(inst_bin)} B), data.bin ({len(data_bin)} B)")


if __name__ == "__main__":
    main()
