#!/usr/bin/env python3
"""
SoC Full-System Simulation Verification for Official Mandatory Test (benchtest + data_ram_10.coe).
Simulates the complete MiniMIPS32_Lite_FullSyS (5-stage pipelined CPU + BHT/BTB + Bus + UART + 7-Seg + LED)
using Vivado 2018.3 xsim with SIMULATION fast-baud mode.
Verifies:
  1) CPU prints exact "Fib Finish." via UART txd
  2) Testbench sends 'T' (0x54) via UART rxd
  3) CPU runs Group-10 random tests (sub, srlv, bltz), writes 0x00000000 to 0x80010400, and prints "All PASS!"
"""

import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]  # code/
SOC_RTL = ROOT / "SoC" / "MiniMIPS32_Lite_FullSyS.srcs" / "sources_1" / "new"
LAB4_TEST = ROOT.parent / "实验4材料" / "综合测试（于永新老师班级）"
INST_COE = LAB4_TEST / "Level1" / "inst_rom.coe"
DATA_COE = LAB4_TEST / "data_ram（于永新老师班级）" / "data_ram_10.coe"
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

TB_SOC_SV = r"""`timescale 1ns/1ps
module tb_soc_benchtest;
    reg         clk = 1'b0;
    reg         locked = 1'b0;
    reg         rxd = 1'b1;
    wire        txd;
    reg  [31:0] sw_1 = 32'h0;
    reg  [31:0] sw_2 = 32'h0;
    wire [31:0] led;
    wire [ 3:0] seg_cs;
    wire [ 7:0] seg_data;
    reg  [ 7:0] btn = 8'h0;

    always #10 clk = ~clk; // 50 MHz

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

    // Host-side receiver using the exact same async_receiver (SIMULATION mode: 1 bit / clk)
    wire       host_rx_ready;
    wire [7:0] host_rx_data;
    async_receiver #(.ClkFrequency(50000000), .Baud(9600)) host_rx (
        .clk            (clk),
        .RxD            (txd),
        .RxD_data_ready (host_rx_ready),
        .RxD_clear      (host_rx_ready),
        .RxD_data       (host_rx_data)
    );

    // Host-side transmitter to send 'T' (0x54) into SoC rxd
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

    reg [7:0] rx_buf [0:63];
    integer   rx_cnt = 0;
    reg       sent_T = 1'b0;
    integer   cyc = 0;

    initial begin
        locked = 1'b0;
        repeat (5) @(posedge clk);
        locked = 1'b1;
    end

    integer k;
    always @(posedge clk) begin
        if (locked) begin
            cyc <= cyc + 1;
            host_tx_start <= 1'b0;

            if (host_rx_ready) begin
                rx_buf[rx_cnt] = host_rx_data;
                rx_cnt = rx_cnt + 1;
                $write("UART_RX_CHAR: 0x%02x (%c)\n", host_rx_data, host_rx_data);
            end

            // After receiving "Fib Finish." (11 chars), send 'T' (0x54)
            if (!sent_T && rx_cnt == 11 && !host_tx_busy) begin
                $display("TB: Received 11 chars, sending 'T' (0x54)...");
                host_tx_data  <= 8'h54;
                host_tx_start <= 1'b1;
                sent_T        <= 1'b1;
            end

            // After receiving "Fib Finish." (11) + "All PASS!" (9) = 20 chars -> check result!
            if (rx_cnt == 20) begin
                $write("UART_FULL_STR: ");
                for (k = 0; k < rx_cnt; k = k + 1) $write("%c", rx_buf[k]);
                $write("\n");
                $display("DATA_RAM_0x400: 0x%08x", dut.data_ram0.mem[256]);
                $display("BP_STATS: cycles=%0d br_total=%0d br_hit=%0d br_miss=%0d",
                         dut.perf_cycles, dut.perf_branch_total, dut.perf_branch_hit, dut.perf_branch_miss);
                $finish;
            end

            if (cyc > 50000) begin
                $write("TIMEOUT! rx_cnt=%0d str=", rx_cnt);
                for (k = 0; k < rx_cnt; k = k + 1) $write("%c", rx_buf[k]);
                $write("\n");
                $display("PC=0x%08x DATA_RAM_0x400=0x%08x", dut.iaddr, dut.data_ram0.mem[256]);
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
    work_dir = Path(tempfile.mkdtemp(prefix="soc_bench_"))
    coe_to_hex(INST_COE, work_dir / "inst.hex")
    coe_to_hex(DATA_COE, work_dir / "data.hex")
    (work_dir / "mem_stubs.sv").write_text(MEM_STUBS_SV, encoding="utf-8")
    (work_dir / "tb_soc_benchtest.sv").write_text(TB_SOC_SV, encoding="utf-8")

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

    print("=== Compiling & Elaborating Full SoC (benchtest + data_ram_10.coe) ===")
    run(
        [xvlog, "--sv", "-d", "SIMULATION", "-i", str(SOC_RTL)]
        + [str(SOC_RTL / f) for f in rtl_files]
        + [str(work_dir / "mem_stubs.sv"), str(work_dir / "tb_soc_benchtest.sv")],
        cwd=work_dir,
    )
    run([xelab, "tb_soc_benchtest", "-s", "soc_bench_sim"], cwd=work_dir)
    out = run([xsim, "soc_bench_sim", "-runall", "--nolog"], cwd=work_dir)
    print(out)

    if "UART_FULL_STR: Fib Finish.All PASS!" in out and "DATA_RAM_0x400: 0x00000000" in out:
        print("\n[PASS] OFFICIAL BENCHTEST (Group 10: sub, srlv, bltz) PASSED 100%!")
    else:
        print("\n[FAIL] Official benchtest did NOT match expected output!")
        sys.exit(1)


if __name__ == "__main__":
    main()
