#!/usr/bin/env python3
"""
Automated Stage-1 CPU Golden Trace Verification Runner.
Assembles each .S test -> runs Lab 3 TEMU for golden_trace.txt -> runs Vivado 2018.3 xsim
on the 5-stage pipelined MiniMIPS32_Lite RTL -> checks 100% bit-exact trace match & BP stats.
"""

import os
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]  # code/
TEMU_DIR = ROOT / "TEMU"
TEMU_EXE = TEMU_DIR / "build" / "temu.exe"
ASM_PY = TEMU_DIR / "tools" / "asm_mips.py"
SRC_DIR = TEMU_DIR / "mips_sc" / "src"
RTL_DIR = ROOT / "CPU" / "Mcpu" / "MiniMIPS_Lite.srcs" / "sources_1" / "new"
VIVADO_BIN = Path(r"K:\Digital_Design\Xilinx\Vivado\2018.3\bin")

TESTS = [
    "logic.S",
    "mem.S",
    "test_all.S",
    "lab4_t1_arith_logic.S",
    "lab4_t2_shift_branch.S",
    "lab4_t3_mem_access.S",
    "lab4_t4_hazards.S",
    "lab4_t5_branch_pred.S",
    "lab4_t6_comprehensive.S",
]

TB_SV = r"""`timescale 1ns/1ps
`include "defines.v"

module tb_cpu_golden;
    reg cpu_clk = 1'b0;
    reg cpu_rst_n = 1'b0;
    always #10 cpu_clk = ~cpu_clk; // 50 MHz

    wire [31:0] iaddr;
    wire [31:0] inst;
    wire        dce, dwe, dbyte;
    wire [31:0] daddr, din, dout;
    wire [31:0] perf_cycles, perf_branch_total, perf_branch_hit, perf_branch_miss;
    wire [31:0] debug_wb_pc, debug_wb_rf_wdata;
    wire        debug_wb_rf_wen;
    wire [4:0]  debug_wb_rf_wnum;

    // 64KB inst_rom & data_ram (exact dist_mem_gen async-read / sync-write behavior)
    reg [31:0] irom [0:16383];
    reg [31:0] dram [0:16383];

    wire mem_sel_irom = dce && (~dwe) && (daddr[31:16] == 16'h8000);
    wire mem_sel_dram = dce && (daddr[31:16] == 16'h8001);

    wire [13:0] irom_addr = mem_sel_irom ? daddr[15:2] : iaddr[15:2];
    wire [31:0] irom_spo  = irom[irom_addr];
    assign inst = irom_spo;

    wire [31:0] dram_spo     = dram[daddr[15:2]];
    wire [31:0] dram_word_le = {dram_spo[7:0], dram_spo[15:8], dram_spo[23:16], dram_spo[31:24]};

    reg [31:0] dram_sb_word_le;
    always @(*) begin
        dram_sb_word_le = dram_word_le;
        case (daddr[1:0])
            2'b00: dram_sb_word_le[7:0]   = din[7:0];
            2'b01: dram_sb_word_le[15:8]  = din[7:0];
            2'b10: dram_sb_word_le[23:16] = din[7:0];
            2'b11: dram_sb_word_le[31:24] = din[7:0];
        endcase
    end

    wire [31:0] dram_w_le = dbyte ? dram_sb_word_le : din;
    wire [31:0] dram_din  = {dram_w_le[7:0], dram_w_le[15:8], dram_w_le[23:16], dram_w_le[31:24]};
    wire        dram_we   = mem_sel_dram && dwe;

    always @(posedge cpu_clk) begin
        if (dram_we) begin
            dram[daddr[15:2]] <= dram_din;
        end
    end

    wire [31:0] irom_word_swapped = {irom_spo[7:0], irom_spo[15:8], irom_spo[23:16], irom_spo[31:24]};
    assign dout = mem_sel_irom ? (dbyte ? irom_spo : irom_word_swapped) :
                  mem_sel_dram ? dram_word_le :
                                 32'h00000000;

    MiniMIPS32_Lite dut (
        .cpu_clk_50M       (cpu_clk),
        .cpu_rst_n         (cpu_rst_n),
        .iaddr             (iaddr),
        .inst              (inst),
        .dce               (dce),
        .dwe               (dwe),
        .dbyte             (dbyte),
        .daddr             (daddr),
        .din               (din),
        .dout              (dout),
        .if_struct_stall   (mem_sel_irom),
        .perf_cycles       (perf_cycles),
        .perf_branch_total (perf_branch_total),
        .perf_branch_hit   (perf_branch_hit),
        .perf_branch_miss  (perf_branch_miss),
        .debug_wb_pc       (debug_wb_pc),
        .debug_wb_rf_wen   (debug_wb_rf_wen),
        .debug_wb_rf_wnum  (debug_wb_rf_wnum),
        .debug_wb_rf_wdata (debug_wb_rf_wdata)
    );

    integer fd;
    integer i;
    integer trap_drain = 0;
    reg     trap_seen  = 1'b0;
    integer cyc        = 0;

    initial begin
        for (i = 0; i < 16384; i = i + 1) begin
            irom[i] = 32'h00000000;
            dram[i] = 32'h00000000;
        end
        $readmemh("inst.hex", irom);
        $readmemh("data.hex", dram);
        fd = $fopen("rtl_trace.txt", "w");

        cpu_rst_n = 1'b0;
        repeat (4) @(posedge cpu_clk);
        cpu_rst_n = 1'b1;
    end

    always @(posedge cpu_clk) begin
        if (cpu_rst_n) begin
            cyc = cyc + 1;
            if (debug_wb_rf_wen && debug_wb_rf_wnum != 5'd0) begin
                $fwrite(fd, "%08x\t%02d\t%08x\n", debug_wb_pc, debug_wb_rf_wnum, debug_wb_rf_wdata);
            end

            // Detect HIT_GOOD_TRAP (0x4a000000 -> 0000004a in little-endian COE format) in ID stage
            if (!trap_seen && dut.id_inst_i == 32'h0000004a) begin
                trap_seen  <= 1'b1;
                trap_drain <= 6;
            end else if (trap_seen) begin
                if (trap_drain == 0) begin
                    $fclose(fd);
                    $display("SIM_DONE cycles=%0d br_total=%0d br_hit=%0d br_miss=%0d",
                             perf_cycles, perf_branch_total, perf_branch_hit, perf_branch_miss);
                    $finish;
                end else begin
                    trap_drain <= trap_drain - 1;
                end
            end

            if (cyc > 200000) begin
                $fclose(fd);
                $display("SIM_TIMEOUT cycles=%0d", cyc);
                $finish;
            end
        end
    end
endmodule
"""


def coe_to_hex(coe_path: Path, hex_path: Path):
    words = []
    in_vec = False
    for line in coe_path.read_text(encoding="utf-8").splitlines():
        s = line.strip()
        if not s:
            continue
        if "memory_initialization_vector" in s:
            in_vec = True
            after = s.split("=", 1)[1].strip()
            if after:
                for tok in after.replace(";", "").replace(",", " ").split():
                    words.append(tok)
            continue
        if in_vec:
            for tok in s.replace(";", "").replace(",", " ").split():
                words.append(tok)
    hex_path.write_text("\n".join(words) + "\n", encoding="utf-8")


def run(cmd, cwd=None, input_text=None):
    res = subprocess.run(
        cmd,
        cwd=str(cwd) if cwd else None,
        input=input_text,
        text=True,
        capture_output=True,
    )
    if res.returncode != 0:
        print(f"COMMAND FAILED: {cmd}")
        print(res.stdout)
        print(res.stderr)
        sys.exit(1)
    return res.stdout


def main():
    work_dir = Path(tempfile.mkdtemp(prefix="mcpu_sim_"))
    tb_path = work_dir / "tb_cpu_golden.sv"
    tb_path.write_text(TB_SV, encoding="utf-8")

    rtl_files = [
        "branch_predictor.sv",
        "hazard_ctrl.sv",
        "if_stage.sv",
        "ifid_reg.sv",
        "regfile.sv",
        "id_stage.sv",
        "idexe_reg.sv",
        "exe_stage.sv",
        "exemem_reg.sv",
        "mem_stage.sv",
        "memwb_reg.sv",
        "wb_stage.sv",
        "MiniMIPS32_Lite.sv",
    ]

    print("=== Compiling & Elaborating MiniMIPS32_Lite RTL with Vivado 2018.3 xsim ===")
    xvlog = str(VIVADO_BIN / "xvlog.bat")
    xelab = str(VIVADO_BIN / "xelab.bat")
    xsim = str(VIVADO_BIN / "xsim.bat")

    run(
        [xvlog, "--sv", "-i", str(RTL_DIR)]
        + [str(RTL_DIR / f) for f in rtl_files]
        + [str(tb_path)],
        cwd=work_dir,
    )
    run([xelab, "tb_cpu_golden", "-s", "cpu_sim"], cwd=work_dir)
    print("Elaboration OK.\n")

    passed = 0
    for name in TESTS:
        src = SRC_DIR / name
        case_dir = work_dir / src.stem
        case_dir.mkdir(parents=True, exist_ok=True)

        # 1. Assemble -> inst.bin, data.bin, inst_rom.coe, data_ram.coe
        run([sys.executable, str(ASM_PY), str(src), str(TEMU_DIR), "--coe"])
        inst_coe = TEMU_DIR / "inst_rom.coe"
        data_coe = TEMU_DIR / "data_ram.coe"
        inst_hex = work_dir / "inst.hex"
        data_hex = work_dir / "data.hex"
        coe_to_hex(inst_coe, inst_hex)
        coe_to_hex(data_coe, data_hex)

        # 2. Run TEMU to generate golden_trace.txt
        golden_path = TEMU_DIR / "golden_trace.txt"
        if golden_path.exists():
            golden_path.unlink()
        run([str(TEMU_EXE)], cwd=TEMU_DIR, input_text="c\nq\n")
        golden_lines = [l.strip() for l in golden_path.read_text(encoding="utf-8").splitlines() if l.strip()]

        # 3. Run Vivado xsim
        rtl_trace = work_dir / "rtl_trace.txt"
        if rtl_trace.exists():
            rtl_trace.unlink()
        out = run([xsim, "cpu_sim", "-runall", "--nolog"], cwd=work_dir)

        stats_line = next((l for l in out.splitlines() if "SIM_DONE" in l or "SIM_TIMEOUT" in l), "")
        rtl_lines = [l.strip() for l in rtl_trace.read_text(encoding="utf-8").splitlines() if l.strip()]

        if golden_lines == rtl_lines and "SIM_DONE" in stats_line:
            print(f"[PASS] {name:26s} | trace={len(rtl_lines):4d} lines | {stats_line.strip()}")
            passed += 1
        else:
            print(f"[FAIL] {name:26s} | golden={len(golden_lines)} vs rtl={len(rtl_lines)} | {stats_line.strip()}")
            for idx in range(min(len(golden_lines), len(rtl_lines))):
                if golden_lines[idx] != rtl_lines[idx]:
                    print(f"  First mismatch at line {idx + 1}:")
                    print(f"    GOLDEN: {golden_lines[idx]}")
                    print(f"    RTL   : {rtl_lines[idx]}")
                    break
            else:
                if len(golden_lines) != len(rtl_lines):
                    print(f"  Length mismatch: golden={len(golden_lines)}, rtl={len(rtl_lines)}")
            sys.exit(1)

    print(f"\nALL {passed}/{len(TESTS)} TESTS PASSED 100% BIT-EXACT GOLDEN TRACE MATCH!")


if __name__ == "__main__":
    main()
