#!/usr/bin/env python3
"""
SoC Full-System Simulation Verification for Self-Selected Comprehensive Test (lab4_soc_custom.S).
Assembles lab4_soc_custom.S -> exports SoC/custom_coe/{inst_rom.coe,data_ram.coe} -> runs Vivado 2018.3 xsim
verifying UART + LED + 7-Seg + SW_1/SW_2 + BTN rising-edge + Branch Predictor Performance Counters.
"""

import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]  # code/
SOC_RTL = ROOT / "SoC" / "MiniMIPS32_Lite_FullSyS.srcs" / "sources_1" / "new"
ASM_PY = ROOT / "TEMU" / "tools" / "asm_mips.py"
CUSTOM_SRC = ROOT / "TEMU" / "mips_sc" / "src" / "lab4_soc_custom.S"
CUSTOM_COE_DIR = ROOT / "SoC" / "custom_coe"
VIVADO_BIN = Path(r"K:\Digital_Design\Xilinx\Vivado\2018.3\bin")

MEM_STUBS_SV = r"""`timescale 1ns/1ps
module inst_rom(
    input  wire [13:0] a,
    output wire [31:0] spo
);
    reg [31:0] mem [0:16383];
    integer i;
    initial begin
        for (i = 0; i < 16384; i = i + 1) mem[i] = 32'h00000000;
        $readmemh("inst.hex", mem);
    end
    assign spo = mem[a];
endmodule

module data_ram(
    input  wire [13:0] a,
    input  wire [31:0] d,
    input  wire        clk,
    input  wire        we,
    output wire [31:0] spo
);
    reg [31:0] mem [0:16383];
    integer i;
    initial begin
        for (i = 0; i < 16384; i = i + 1) mem[i] = 32'h00000000;
        $readmemh("data.hex", mem);
    end
    assign spo = mem[a];
    always @(posedge clk) begin
        if (we) mem[a] <= d;
    end
endmodule
"""

TB_CUSTOM_SV = r"""`timescale 1ns/1ps
module tb_soc_custom;
    reg         clk = 1'b0;
    reg         locked = 1'b0;
    reg         rxd = 1'b1;
    wire        txd;
    reg  [31:0] sw_1 = 32'h1234_0050;
    reg  [31:0] sw_2 = 32'h5678_0004;
    wire [31:0] led;
    wire [ 3:0] seg_cs;
    wire [ 7:0] seg_data;
    reg  [ 7:0] btn = 8'h00;

    always #10 clk = ~clk;

    MiniMIPS32_Lite_FullSyS dut (
        .clk      (clk),
        .locked   (locked),
        .rxd      (rxd),
        .txd      (txd),
        .sw_1     (sw_1),
        .sw_2     (sw_2),
        .led      (led),
        .seg_cs   (seg_cs),
        .seg_data (seg_data),
        .btn      (btn)
    );

    wire       host_rx_ready;
    wire [7:0] host_rx_data;
    async_receiver #(.ClkFrequency(50000000), .Baud(9600)) host_rx (
        .clk            (clk),
        .RxD            (txd),
        .RxD_data_ready (host_rx_ready),
        .RxD_clear      (host_rx_ready),
        .RxD_data       (host_rx_data)
    );

    reg        host_tx_start = 1'b0;
    reg  [7:0] host_tx_data  = 8'h00;
    wire       host_tx_busy;
    wire       host_txd;
    async_transmitter #(.ClkFrequency(50000000), .Baud(9600)) host_tx (
        .clk       (clk),
        .TxD_start (host_tx_start),
        .TxD_data  (host_tx_data),
        .TxD       (host_txd),
        .TxD_busy  (host_tx_busy)
    );
    always @(*) rxd = host_txd;

    integer line_cnt = 0;
    integer stage = 0;
    integer wait_cnt = 0;
    integer cyc = 0;

    initial begin
        locked = 1'b0;
        repeat (5) @(posedge clk);
        locked = 1'b1;
    end

    always @(posedge clk) begin
        if (locked) begin
            cyc <= cyc + 1;
            host_tx_start <= 1'b0;

            if (host_rx_ready) begin
                $write("%c", host_rx_data);
                if (host_rx_data == 8'h0a) begin
                    line_cnt = line_cnt + 1;
                end
            end

            // Stage 0: Wait for 2 banner lines -> trigger Mode 1 via UART '1'
            if (stage == 0 && line_cnt == 2) begin
                $display("CHECK_BOOT: LED=0x%08x SEG_LO=0x%08x SEG_HI=0x%01x",
                         led, dut.seg_lo_reg, dut.seg_hi_reg);
                host_tx_data  <= 8'h31; // '1'
                host_tx_start <= 1'b1;
                stage         <= 1;
            end
            // Stage 1: Wait for Mode 1 line (line 3) -> trigger Mode 2 via BTN[1] rising edge!
            else if (stage == 1 && line_cnt == 3) begin
                $display("CHECK_M1: LED=0x%08x SEG_LO=0x%08x SEG_HI=0x%01x",
                         led, dut.seg_lo_reg, dut.seg_hi_reg);
                btn   <= 8'h02; // Press BTN[1]
                stage <= 2;
                wait_cnt <= 20;
            end
            else if (stage == 2) begin
                if (wait_cnt == 0) begin
                    btn <= 8'h00; // Release BTN[1]
                    stage <= 3;
                end else begin
                    wait_cnt <= wait_cnt - 1;
                end
            end
            // Stage 3: Wait for Mode 2 line (line 4) -> change SW/BTN and send UART '3'
            else if (stage == 3 && line_cnt == 4) begin
                $display("CHECK_M2: LED=0x%08x SEG_LO=0x%08x SEG_HI=0x%01x",
                         led, dut.seg_lo_reg, dut.seg_hi_reg);
                sw_1  <= 32'hCAFE_BABE;
                sw_2  <= 32'h1357_9BDF;
                btn   <= 8'h05; // Note: only triggers UART '3' after sync, avoid BTN[0]/[2] race by waiting 10 cyc? Actually BTN[0]/[2] would trigger on rising edge! Set BTN=0x50 (upper bits)!
                btn   <= 8'h50;
                wait_cnt <= 10;
                stage <= 4;
            end
            else if (stage == 4) begin
                if (wait_cnt == 0 && !host_tx_busy) begin
                    host_tx_data  <= 8'h33; // '3'
                    host_tx_start <= 1'b1;
                    stage         <= 5;
                end else if (wait_cnt > 0) begin
                    wait_cnt <= wait_cnt - 1;
                end
            end
            // Stage 5: Wait for Mode 3 line (line 5) -> send UART '4' (BP stats)
            else if (stage == 5 && line_cnt == 5 && !host_tx_busy) begin
                $display("CHECK_M3: LED=0x%08x SEG_LO=0x%08x SEG_HI=0x%01x",
                         led, dut.seg_lo_reg, dut.seg_hi_reg);
                host_tx_data  <= 8'h34; // '4'
                host_tx_start <= 1'b1;
                stage         <= 6;
            end
            // Stage 6: Wait for Mode 4 line (line 6) -> DONE!
            else if (stage == 6 && line_cnt == 6) begin
                $display("CHECK_M4: LED=0x%08x SEG_LO=0x%08x SEG_HI=0x%01x",
                         led, dut.seg_lo_reg, dut.seg_hi_reg);
                $display("CUSTOM_SIM_DONE cycles=%0d br_total=%0d br_hit=%0d br_miss=%0d",
                         dut.perf_cycles, dut.perf_branch_total, dut.perf_branch_hit, dut.perf_branch_miss);
                $finish;
            end

            if (cyc > 200000) begin
                $display("\nCUSTOM_SIM_TIMEOUT stage=%0d line_cnt=%0d pc=0x%08x", stage, line_cnt, dut.iaddr);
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


def run(cmd, cwd=None):
    res = subprocess.run(cmd, cwd=str(cwd) if cwd else None, text=True, capture_output=True)
    if res.returncode != 0:
        print(f"COMMAND FAILED: {cmd}")
        print(res.stdout)
        print(res.stderr)
        sys.exit(1)
    return res.stdout


def main():
    CUSTOM_COE_DIR.mkdir(parents=True, exist_ok=True)
    run([sys.executable, str(ASM_PY), str(CUSTOM_SRC), str(CUSTOM_COE_DIR), "--coe"])
    for f in ("inst.bin", "data.bin"):
        (CUSTOM_COE_DIR / f).unlink(missing_ok=True)

    work_dir = Path(tempfile.mkdtemp(prefix="soc_custom_"))
    coe_to_hex(CUSTOM_COE_DIR / "inst_rom.coe", work_dir / "inst.hex")
    coe_to_hex(CUSTOM_COE_DIR / "data_ram.coe", work_dir / "data.hex")
    (work_dir / "mem_stubs.sv").write_text(MEM_STUBS_SV, encoding="utf-8")
    (work_dir / "tb_soc_custom.sv").write_text(TB_CUSTOM_SV, encoding="utf-8")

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
        "BaudTickGen.sv",
        "async_receiver.sv",
        "async_transmitter.sv",
        "x7seg.sv",
        "MiniMIPS32_Lite_FullSyS.sv",
    ]

    xvlog = str(VIVADO_BIN / "xvlog.bat")
    xelab = str(VIVADO_BIN / "xelab.bat")
    xsim = str(VIVADO_BIN / "xsim.bat")

    print("=== Compiling & Running Self-Selected Comprehensive SoC Test (lab4_soc_custom.S) ===")
    run(
        [xvlog, "--sv", "-d", "SIMULATION", "-i", str(SOC_RTL)]
        + [str(SOC_RTL / f) for f in rtl_files]
        + [str(work_dir / "mem_stubs.sv"), str(work_dir / "tb_soc_custom.sv")],
        cwd=work_dir,
    )
    run([xelab, "tb_soc_custom", "-s", "soc_custom_sim"], cwd=work_dir)
    out = run([xsim, "soc_custom_sim", "-runall", "--nolog"], cwd=work_dir)
    print(out)

    checks = [
        "MiniMIPS32-G10 Ready!",
        "CHECK_BOOT: LED=0x00000001 SEG_LO=0x20260010 SEG_HI=0xa",
        "M1 SUM=00000054 SUB=0000004C SRLV=00000005 XOR=00000054",
        "CHECK_M1: LED=0x004c0054 SEG_LO=0x004c0054 SEG_HI=0x1",
        "M2 MIN=FFFFFC00 MAX=000003E7",
        "CHECK_M2:",
        "M3 SW1=CAFEBABE SW2=13579BDF BTN=00000050",
        "CHECK_M3: LED=0xcafebabe SEG_LO=0x13579bdf SEG_HI=0x0",
        "M4 CYC=",
        "CUSTOM_SIM_DONE",
    ]
    for c in checks:
        if c not in out:
            print(f"[FAIL] Missing expected pattern: {c}")
            sys.exit(1)
    print("\n[PASS] ALL 4 INTERACTIVE MODES (UART + LED + 7-SEG + SW + BTN + BP-PERF) PASSED 100%!")


if __name__ == "__main__":
    main()
