module MiniMIPS32_Lite_FullSyS(
    input sys_clk,
    input sys_rst_n
);

    logic cpu_clk;
    logic cpu_rst_n;
    logic locked;

    // 时钟分频（100MHz -> 50MHz）
    clkdiv clocking0 (
        .clk_out (cpu_clk),
        .resetn  (sys_rst_n),
        .locked  (locked),
        .clk_in  (sys_clk)
    );

    // 将 locked 信号转为后级电路的低有效复位信号 cpu_rst_n
    always_ff @(posedge cpu_clk or negedge locked) begin
        if (~locked) cpu_rst_n <= 1'b0;
        else         cpu_rst_n <= 1'b1;
    end

    wire [31:0] debug_wb_pc;
    wire        debug_wb_rf_wen;
    wire [ 4:0] debug_wb_rf_wnum;
    wire [31:0] debug_wb_rf_wdata;

    logic [31:0] iaddr;
    logic [31:0] inst;
    logic        dce;
    logic        dwe;
    logic        dbyte;
    logic [31:0] daddr;
    logic [31:0] din;
    logic [31:0] dout;

    logic [31:0] perf_cycles;
    logic [31:0] perf_branch_total;
    logic [31:0] perf_branch_hit;
    logic [31:0] perf_branch_miss;

    // 地址译码：0x8000_xxxx -> inst_rom（MEM 优先），0x8001_xxxx -> data_ram
    wire mem_sel_irom = dce && (~dwe) && (daddr[31:16] == 16'h8000);
    wire mem_sel_dram = dce && (daddr[31:16] == 16'h8001);

    wire [13:0] irom_addr = mem_sel_irom ? daddr[15:2] : iaddr[15:2];
    logic [31:0] irom_spo;
    assign inst = irom_spo;

    // data_ram 字节序适配与 sb 单周期读-改-写
    logic [31:0] dram_spo;
    wire  [31:0] dram_word_le = {dram_spo[7:0], dram_spo[15:8], dram_spo[23:16], dram_spo[31:24]};

    logic [31:0] dram_sb_word_le;
    always_comb begin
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

    // inst_rom 的 lb 直接按 spo 低字节序读取（兼容官方 benchtest.coe 字符串排布）
    wire [31:0] irom_word_swapped = {irom_spo[7:0], irom_spo[15:8], irom_spo[23:16], irom_spo[31:24]};
    assign dout = mem_sel_irom ? (dbyte ? irom_spo : irom_word_swapped) :
                  mem_sel_dram ? dram_word_le :
                                 32'h00000000;

    MiniMIPS32_Lite MiniMIPS32_Lite0 (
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

    inst_rom inst_rom0 (
        .a   (irom_addr),
        .spo (irom_spo)
    );

    data_ram data_ram0 (
        .a   (daddr[15:2]),
        .d   (dram_din),
        .clk (cpu_clk),
        .we  (dram_we),
        .spo (dram_spo)
    );

endmodule
