`timescale 1ns/1ps
module tb_MiniMIPS32_Lite_FullSyS();
    // 时钟与复位信号
    logic sys_clk = 0;
    logic sys_rst_n = 0;
    initial forever #5 sys_clk = ~sys_clk;
    initial begin
        sys_rst_n = 0;
        #25;
        sys_rst_n = 1;
    end

    // 原型系统
    MiniMIPS32_Lite_FullSyS SoC(
        .sys_clk(sys_clk),
        .sys_rst_n(sys_rst_n)
    );

    // CPU 调试与性能统计信号
    logic        cpu_clk, cpu_rst_n;
    logic [31:0] debug_wb_pc;
    logic        debug_wb_rf_wen;
    logic [ 4:0] debug_wb_rf_wnum;
    logic [31:0] debug_wb_rf_wdata;

    assign cpu_clk           = SoC.cpu_clk;
    assign cpu_rst_n         = SoC.cpu_rst_n;
    assign debug_wb_pc       = SoC.debug_wb_pc;
    assign debug_wb_rf_wen   = SoC.debug_wb_rf_wen;
    assign debug_wb_rf_wnum  = SoC.debug_wb_rf_wnum;
    assign debug_wb_rf_wdata = SoC.debug_wb_rf_wdata;

    always @(posedge cpu_clk) begin
        if (cpu_rst_n && debug_wb_rf_wen && debug_wb_rf_wnum != 5'd0) begin
            $display("--------------------------------------------------------------");
            $display("[%0t] ns", $time);
            $display("reference: PC = 0x%08x, wb_rf_wnum = %02d, wb_rf_wdata = 0x%08x",
                     debug_wb_pc, debug_wb_rf_wnum, debug_wb_rf_wdata);
            $display("--------------------------------------------------------------");
        end
    end
endmodule
