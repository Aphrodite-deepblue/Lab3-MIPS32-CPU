`include "defines.v"

// 64项直接映射 2-bit 饱和计数器 BHT + BTB 动态分支预测器（含硬件性能计数器）
module branch_predictor (
    input  wire                  cpu_clk_50M,
    input  wire                  cpu_rst_n,

    // IF 阶段预测查询接口
    input  wire [`INST_ADDR_BUS] if_pc,
    output wire                  pred_taken,
    output wire [`INST_ADDR_BUS] pred_target,

    // EXE 阶段分支结果反馈与更新接口
    input  wire                  bp_update_en,
    input  wire [`INST_ADDR_BUS] bp_update_pc,
    input  wire                  bp_actual_taken,
    input  wire [`INST_ADDR_BUS] bp_actual_target,
    input  wire                  bp_mispredict,

    // 硬件性能统计计数器输出（供仿真与 SoC MMIO 只读访问）
    output reg  [`WORD_BUS]      perf_cycles,
    output reg  [`WORD_BUS]      perf_branch_total,
    output reg  [`WORD_BUS]      perf_branch_hit,
    output reg  [`WORD_BUS]      perf_branch_miss
);

    // 索引与标签划分（面向 64KB inst_rom 空间 0x8000_0000~0x8000_FFFF）
    // pc[1:0] 恒为 2'b00，pc[7:2] 为 6 位索引，pc[15:8] 为 8 位标签，target 存 [15:2]（14位）
    reg        btb_valid  [0:`BP_ENTRIES-1];
    reg [7:0]  btb_tag    [0:`BP_ENTRIES-1];
    reg [13:0] btb_target [0:`BP_ENTRIES-1];
    reg [1:0]  bht        [0:`BP_ENTRIES-1]; // 00:强不跳 01:弱不跳 10:弱跳 11:强跳

    wire [`BP_IDX_BITS-1:0] if_idx  = if_pc[7:2];
    wire [7:0]              if_tag  = if_pc[15:8];
    wire                    if_in_rom = (if_pc[31:16] == 16'h8000);

    wire btb_hit = if_in_rom && btb_valid[if_idx] && (btb_tag[if_idx] == if_tag);
    assign pred_taken  = btb_hit && bht[if_idx][1];
    assign pred_target = {16'h8000, btb_target[if_idx], 2'b00};

    wire [`BP_IDX_BITS-1:0] upd_idx = bp_update_pc[7:2];
    wire [7:0]              upd_tag = bp_update_pc[15:8];
    wire                    upd_in_rom = (bp_update_pc[31:16] == 16'h8000) &&
                                         (bp_actual_target[31:16] == 16'h8000);
    wire                    same_entry = btb_valid[upd_idx] && (btb_tag[upd_idx] == upd_tag);

    integer i;
    always @(posedge cpu_clk_50M) begin
        if (cpu_rst_n == `RST_ENABLE) begin
            for (i = 0; i < `BP_ENTRIES; i = i + 1) begin
                btb_valid[i]  <= 1'b0;
                btb_tag[i]    <= 8'h00;
                btb_target[i] <= 14'h0000;
                bht[i]        <= 2'b01; // 复位初始化为弱不跳转
            end
            perf_cycles       <= `ZERO_WORD;
            perf_branch_total <= `ZERO_WORD;
            perf_branch_hit   <= `ZERO_WORD;
            perf_branch_miss  <= `ZERO_WORD;
        end else begin
            perf_cycles <= perf_cycles + 32'd1;

            if (bp_update_en) begin
                perf_branch_total <= perf_branch_total + 32'd1;
                if (bp_mispredict)
                    perf_branch_miss <= perf_branch_miss + 32'd1;
                else
                    perf_branch_hit  <= perf_branch_hit + 32'd1;

                if (upd_in_rom) begin
                    btb_valid[upd_idx]  <= 1'b1;
                    btb_tag[upd_idx]    <= upd_tag;
                    btb_target[upd_idx] <= bp_actual_target[15:2];

                    if (!same_entry) begin
                        // 首次写入或替换冲突项时重置 2-bit 计数器
                        bht[upd_idx] <= bp_actual_taken ? 2'b10 : 2'b01;
                    end else begin
                        if (bp_actual_taken) begin
                            if (bht[upd_idx] != 2'b11)
                                bht[upd_idx] <= bht[upd_idx] + 2'b01;
                        end else begin
                            if (bht[upd_idx] != 2'b00)
                                bht[upd_idx] <= bht[upd_idx] - 2'b01;
                        end
                    end
                end
            end
        end
    end

endmodule
