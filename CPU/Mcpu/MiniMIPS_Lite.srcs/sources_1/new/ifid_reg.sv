`include "defines.v"

module ifid_reg (
    input  wire                  cpu_clk_50M,
    input  wire                  cpu_rst_n,
    input  wire                  stall_ifid,
    input  wire                  flush_ifid,

    // 来自取指阶段与分支预测器的信息
    input  wire [`INST_ADDR_BUS] if_pc,
    input  wire [`INST_BUS]      inst,
    input  wire                  if_pred_taken,
    input  wire [`INST_ADDR_BUS] if_pred_target,

    // 送至译码阶段的信息
    output reg  [`INST_ADDR_BUS] id_pc,
    output reg  [`INST_BUS]      id_inst,
    output reg                   id_pred_taken,
    output reg  [`INST_ADDR_BUS] id_pred_target
`ifndef SYNTHESIS_NO_DEBUG
    ,
    input  wire [`INST_ADDR_BUS] if_debug_wb_pc,
    output reg  [`INST_ADDR_BUS] id_debug_wb_pc
`endif
);

    always @(posedge cpu_clk_50M) begin
        if (cpu_rst_n == `RST_ENABLE || flush_ifid) begin
            id_pc          <= `PC_INIT;
            id_inst        <= `ZERO_WORD;
            id_pred_taken  <= 1'b0;
            id_pred_target <= `PC_INIT;
`ifndef SYNTHESIS_NO_DEBUG
            id_debug_wb_pc <= `PC_INIT;
`endif
        end else if (!stall_ifid) begin
            id_pc          <= if_pc;
            id_inst        <= inst;
            id_pred_taken  <= if_pred_taken;
            id_pred_target <= if_pred_target;
`ifndef SYNTHESIS_NO_DEBUG
            id_debug_wb_pc <= if_debug_wb_pc;
`endif
        end
    end

endmodule
