`include "defines.v"

module exemem_reg (
    input  wire                  cpu_clk_50M,
    input  wire                  cpu_rst_n,

    // 来自执行阶段的信息
    input  wire [`ALUOP_BUS]     exe_aluop,
    input  wire [`REG_ADDR_BUS]  exe_wa,
    input  wire                  exe_wreg,
    input  wire [`REG_BUS]       exe_wd,
    input  wire [`REG_BUS]       exe_din,
    input  wire                  exe_mem_re,
    input  wire                  exe_mem_we,
    input  wire                  exe_mem_byte,

    // 送至访存阶段的信息
    output reg  [`ALUOP_BUS]     mem_aluop,
    output reg  [`REG_ADDR_BUS]  mem_wa,
    output reg                   mem_wreg,
    output reg  [`REG_BUS]       mem_wd,
    output reg  [`REG_BUS]       mem_din,
    output reg                   mem_re,
    output reg                   mem_we,
    output reg                   mem_byte
`ifndef SYNTHESIS_NO_DEBUG
    ,
    input  wire [`INST_ADDR_BUS] exe_debug_wb_pc,
    output reg  [`INST_ADDR_BUS] mem_debug_wb_pc
`endif
);

    always @(posedge cpu_clk_50M) begin
        if (cpu_rst_n == `RST_ENABLE) begin
            mem_aluop       <= `MINIMIPS32_NOP;
            mem_wa          <= `REG_NOP;
            mem_wreg        <= `WRITE_DISABLE;
            mem_wd          <= `ZERO_WORD;
            mem_din         <= `ZERO_WORD;
            mem_re          <= 1'b0;
            mem_we          <= 1'b0;
            mem_byte        <= 1'b0;
`ifndef SYNTHESIS_NO_DEBUG
            mem_debug_wb_pc <= `PC_INIT;
`endif
        end else begin
            mem_aluop       <= exe_aluop;
            mem_wa          <= exe_wa;
            mem_wreg        <= exe_wreg;
            mem_wd          <= exe_wd;
            mem_din         <= exe_din;
            mem_re          <= exe_mem_re;
            mem_we          <= exe_mem_we;
            mem_byte        <= exe_mem_byte;
`ifndef SYNTHESIS_NO_DEBUG
            mem_debug_wb_pc <= exe_debug_wb_pc;
`endif
        end
    end

endmodule
