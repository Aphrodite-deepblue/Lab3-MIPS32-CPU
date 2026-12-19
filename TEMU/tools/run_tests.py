#!/usr/bin/env python3
"""
End-to-end automated verification suite for TEMU (Group 10 - MiniMIPS32_Lite).
Verifies:
  1. logic.S and mem.S (official framework testcases)
  2. test_all.S (all 17 Group-10 instructions + edge cases)
  3. Golden Trace accuracy (PC, reg num, value; excludes $zero, branch, store, nop, trap)
  4. Debugger commands: help, si, si N, info r, info w, x N EXPR, w EXPR, d N, c, q
  5. Expression evaluator: arithmetic, precedence, parentheses, unary -, deref *, logic, $v1/$ra/$pc
"""

import re
import subprocess
import sys
from pathlib import Path

from asm_mips import assemble

TEMU_DIR = Path(__file__).resolve().parent.parent
TEMU_BIN = TEMU_DIR / "build" / ("temu.exe" if sys.platform == "win32" else "temu")


def run_temu(asm_path: Path, commands: str):
    inst_bin, data_bin = assemble(asm_path.read_text(encoding="utf-8"))
    (TEMU_DIR / "inst.bin").write_bytes(inst_bin)
    (TEMU_DIR / "data.bin").write_bytes(data_bin)
    proc = subprocess.run(
        [str(TEMU_BIN), asm_path.stem],
        cwd=str(TEMU_DIR),
        input=commands,
        text=True,
        capture_output=True,
        timeout=15,
    )
    assert proc.returncode == 0, f"TEMU exited with {proc.returncode}:\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}"
    trace_path = TEMU_DIR / "golden_trace.txt"
    trace_lines = [ln.strip() for ln in trace_path.read_text(encoding="utf-8").splitlines() if ln.strip()]
    return proc.stdout, trace_lines


def parse_regs(stdout: str):
    regs = {}
    for m in re.finditer(r"(\$[a-z0-9]+)\s+0x([0-9a-fA-F]{8})", stdout):
        regs[m.group(1)] = int(m.group(2), 16)
    return regs


def test_logic():
    out, trace = run_temu(TEMU_DIR / "mips_sc" / "src" / "logic.S", "c\ninfo r\nq\n")
    assert "HIT GOOD TRAP" in out
    regs = parse_regs(out)
    assert regs["$at"] == 0x10101010, f"got {hex(regs['$at'])}"
    assert regs["$v0"] == 0x01011111, f"got {hex(regs['$v0'])}"
    assert regs["$t0"] == 0x00001010, f"got {hex(regs['$t0'])}"
    expected_trace = [
        "80000000\t01\t10100000",
        "80000004\t01\t10101010",
        "80000008\t02\t01010000",
        "8000000c\t02\t01011111",
        "80000010\t08\t00001010",
    ]
    assert trace == expected_trace, f"logic.S trace mismatch:\ngot: {trace}\nexp: {expected_trace}"
    print("[PASS] logic.S + Golden Trace")


def test_mem():
    out, trace = run_temu(
        TEMU_DIR / "mips_sc" / "src" / "mem.S",
        "c\ninfo r\nx 3 0x80010000\nq\n",
    )
    assert "HIT GOOD TRAP" in out
    regs = parse_regs(out)
    assert regs["$s0"] == 0x80010000
    assert regs["$at"] == 0x44556677
    assert regs["$v0"] == 0x44556677
    assert "0x80010000:  0xffeeddcc" in out, f"Memory scan mismatch:\n{out}"
    assert "0x80010008:  0x44556677" in out, f"Memory scan mismatch:\n{out}"
    # Verify lb signed extension appeared in trace (0xffffffff) and sb/sw/nop were excluded
    assert any(ln.endswith("\t02\tffffffff") for ln in trace), f"Missing lb sign-ext in trace: {trace}"
    assert len(trace) == 9, f"Expected 9 reg-write trace lines in mem.S, got {len(trace)}: {trace}"
    print("[PASS] mem.S + x memory scan + Golden Trace")


def test_all_instructions():
    out, trace = run_temu(
        TEMU_DIR / "mips_sc" / "src" / "test_all.S",
        "c\ninfo r\nx 4 0x80010000\nq\n",
    )
    assert "HIT GOOD TRAP" in out
    regs = parse_regs(out)
    expected_regs = {
        "$zero": 0x00000000,
        "$t0": 0x12345678,
        "$t1": 0x00000670,
        "$t2": 0x000000ff,
        "$t3": 0x000006ff,
        "$t4": 0x00000600,
        "$t5": 0x000000ff,
        "$s0": 0xfffffffb,
        "$s1": 0x0000000c,
        "$s2": 0x00000007,
        "$s3": 0x00000005,
        "$s4": 0xfffffffb,
        "$s5": 0x00000050,
        "$s6": 0xf0000000,
        "$s7": 0x00000004,
        "$t6": 0x0f000000,
        "$a0": 0x80010000,
        "$a1": 0x12345678,
        "$a2": 0x89abcdef,
        "$a3": 0x12345678,
        "$v0": 0x00000080,
        "$v1": 0xffffff80,
        "$t7": 0x00000003,
        "$t8": 0x00000000,
        "$t9": 0x00000000,
        "$ra": 0x00007777,
    }
    for k, v in expected_regs.items():
        assert regs.get(k) == v, f"Reg {k} mismatch: got 0x{regs.get(k, -1):08x}, expected 0x{v:08x}"

    # Verify $zero (00) never appears in golden_trace.txt
    for ln in trace:
        parts = ln.split("\t")
        assert len(parts) == 3, f"Bad trace line: {ln}"
        assert parts[1] != "00", f"$zero leaked into trace: {ln}"
    # Verify $ra (31) appears at the end
    assert trace[-1].endswith("\t31\t00007777"), f"Last trace line unexpected: {trace[-1]}"
    print(f"[PASS] test_all.S (all 17 instructions + $zero/$ra + {len(trace)} Golden Trace entries)")


def test_debugger_expr_watchpoint():
    cmds = "\n".join([
        "help",
        "si",
        "info r",
        "si 2",
        "w $t0 == 0x1010",
        "info w",
        "c",
        "info r",
        "d 0",
        "info w",
        "c",
        "q",
    ]) + "\n"
    out, _ = run_temu(TEMU_DIR / "mips_sc" / "src" / "logic.S", cmds)
    assert "Watchpoint 0 set: $t0 == 0x1010" in out, out
    assert "Watchpoint 0 triggered" in out, out
    assert "Old value = 0x00000000" in out and "New value = 0x00000001" in out, out
    assert "Watchpoint 0 deleted." in out, out
    assert "No watchpoints." in out, out
    assert "HIT GOOD TRAP" in out, out

    # Test complex expressions including dereference, precedence, unary -, $v1, $ra, error handling
    cmds_expr = "\n".join([
        "c",
        "x 1 $a0 + 4 * 2",
        "w *(0x80010008) == 0x12345678 && ($v1 == -128) && ($ra == 0x7777)",
        "info w",
        "x 1 10 / 0",
        "q",
    ]) + "\n"
    out2, _ = run_temu(TEMU_DIR / "mips_sc" / "src" / "test_all.S", cmds_expr)
    assert "0x80010008:  0x12345678" in out2, out2
    assert "current value = 0x00000001" in out2, out2
    assert "Division by zero" in out2, out2
    print("[PASS] Debugger commands (si/info/x/w/d/c/help) + Expression evaluator")


if __name__ == "__main__":
    assert TEMU_BIN.exists(), f"TEMU binary not found at {TEMU_BIN}"
    test_logic()
    test_mem()
    test_all_instructions()
    test_debugger_expr_watchpoint()
    print("\nALL TESTS PASSED SUCCESSFULLY!")
