`include "defines.v"

module idexe_reg (
    input  wire                  cpu_clk_50M,
    input  wire                  cpu_rst_n,
    input  wire                  flush_idexe,

    // 来自译码阶段的信息
    input  wire [`ALUTYPE_BUS]   id_alutype,
    input  wire [`ALUOP_BUS]     id_aluop,
    input  wire [`REG_BUS]       id_src1,
    input  wire [`REG_BUS]       id_src2,
    input  wire [`REG_BUS]       id_rt_val,
    input  wire [`REG_ADDR_BUS]  id_rs,
    input  wire [`REG_ADDR_BUS]  id_rt,
    input  wire                  id_src1_is_reg,
    input  wire                  id_src2_is_reg,
    input  wire [`REG_ADDR_BUS]  id_wa,
    input  wire                  id_wreg,
    input  wire                  id_is_branch,
    input  wire [`INST_ADDR_BUS] id_branch_offset,
    input  wire [`INST_ADDR_BUS] id_pc,
    input  wire                  id_pred_taken,
    input  wire [`INST_ADDR_BUS] id_pred_target,
    input  wire                  id_mem_re,
    input  wire                  id_mem_we,
    input  wire                  id_mem_byte,

    // 送至执行阶段的信息
    output reg  [`ALUTYPE_BUS]   exe_alutype,
    output reg  [`ALUOP_BUS]     exe_aluop,
    output reg  [`REG_BUS]       exe_src1,
    output reg  [`REG_BUS]       exe_src2,
    output reg  [`REG_BUS]       exe_rt_val,
    output reg  [`REG_ADDR_BUS]  exe_rs,
    output reg  [`REG_ADDR_BUS]  exe_rt,
    output reg                   exe_src1_is_reg,
    output reg                   exe_src2_is_reg,
    output reg  [`REG_ADDR_BUS]  exe_wa,
    output reg                   exe_wreg,
    output reg                   exe_is_branch,
    output reg  [`INST_ADDR_BUS] exe_branch_offset,
    output reg  [`INST_ADDR_BUS] exe_pc,
    output reg                   exe_pred_taken,
    output reg  [`INST_ADDR_BUS] exe_pred_target,
    output reg                   exe_mem_re,
    output reg                   exe_mem_we,
    output reg                   exe_mem_byte
`ifndef SYNTHESIS_NO_DEBUG
    ,
    input  wire [`INST_ADDR_BUS] id_debug_wb_pc,
    output reg  [`INST_ADDR_BUS] exe_debug_wb_pc
`endif
);

    always @(posedge cpu_clk_50M) begin
        if (cpu_rst_n == `RST_ENABLE || flush_idexe) begin
            exe_alutype       <= `NOP;
            exe_aluop         <= `MINIMIPS32_NOP;
            exe_src1          <= `ZERO_WORD;
            exe_src2          <= `ZERO_WORD;
            exe_rt_val        <= `ZERO_WORD;
            exe_rs            <= `REG_NOP;
            exe_rt            <= `REG_NOP;
            exe_src1_is_reg   <= 1'b0;
            exe_src2_is_reg   <= 1'b0;
            exe_wa            <= `REG_NOP;
            exe_wreg          <= `WRITE_DISABLE;
            exe_is_branch     <= 1'b0;
            exe_branch_offset <= `ZERO_WORD;
            exe_pc            <= `PC_INIT;
            exe_pred_taken    <= 1'b0;
            exe_pred_target   <= `PC_INIT;
            exe_mem_re        <= 1'b0;
            exe_mem_we        <= 1'b0;
            exe_mem_byte      <= 1'b0;
`ifndef SYNTHESIS_NO_DEBUG
            exe_debug_wb_pc   <= `PC_INIT;
`endif
        end else begin
            exe_alutype       <= id_alutype;
            exe_aluop         <= id_aluop;
            exe_src1          <= id_src1;
            exe_src2          <= id_src2;
            exe_rt_val        <= id_rt_val;
            exe_rs            <= id_rs;
            exe_rt            <= id_rt;
            exe_src1_is_reg   <= id_src1_is_reg;
            exe_src2_is_reg   <= id_src2_is_reg;
            exe_wa            <= id_wa;
            exe_wreg          <= id_wreg;
            exe_is_branch     <= id_is_branch;
            exe_branch_offset <= id_branch_offset;
            exe_pc            <= id_pc;
            exe_pred_taken    <= id_pred_taken;
            exe_pred_target   <= id_pred_target;
            exe_mem_re        <= id_mem_re;
            exe_mem_we        <= id_mem_we;
            exe_mem_byte      <= id_mem_byte;
`ifndef SYNTHESIS_NO_DEBUG
            exe_debug_wb_pc   <= id_debug_wb_pc;
`endif
        end
    end

endmodule
