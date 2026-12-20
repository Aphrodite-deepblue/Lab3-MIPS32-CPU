`include "defines.v"

module mem_stage (
    // 来自 EXE/MEM 流水寄存器
    input  wire [`ALUOP_BUS]     mem_aluop_i,
    input  wire [`REG_ADDR_BUS]  mem_wa_i,
    input  wire                  mem_wreg_i,
    input  wire [`REG_BUS]       mem_wd_i,
    input  wire [`REG_BUS]       mem_din_i,
    input  wire                  mem_re_i,
    input  wire                  mem_we_i,
    input  wire                  mem_byte_i,

    // 数据总线 / 外设接口
    output wire                  dce,
    output wire                  dwe,
    output wire                  dbyte,
    output wire [`WORD_BUS]      daddr,
    output wire [`WORD_BUS]      din,
    input  wire [`WORD_BUS]      dout,

    // 送至 MEM/WB 与 EXE 前推路径
    output wire [`REG_ADDR_BUS]  mem_wa_o,
    output wire                  mem_wreg_o,
    output wire [`REG_BUS]       mem_dreg_o
`ifndef SYNTHESIS_NO_DEBUG
    ,
    input  wire [`INST_ADDR_BUS] mem_debug_wb_pc,
    output wire [`INST_ADDR_BUS] debug_wb_pc
`endif
);

    // 驱动外部数据/外设总线
    assign dce   = mem_re_i | mem_we_i;
    assign dwe   = mem_we_i;
    assign dbyte = mem_byte_i;
    assign daddr = mem_wd_i;
    assign din   = mem_din_i;

    // lb 按低 2 位地址选出对应字节并做符号扩展；lw 直接使用 32 位 dout
    reg [7:0] load_byte;
    always @(*) begin
        case (mem_wd_i[1:0])
            2'b00:   load_byte = dout[7:0];
            2'b01:   load_byte = dout[15:8];
            2'b10:   load_byte = dout[23:16];
            default: load_byte = dout[31:24];
        endcase
    end

    wire [`REG_BUS] load_val = mem_byte_i ? {{24{load_byte[7]}}, load_byte} : dout;

    assign mem_wa_o   = mem_wa_i;
    assign mem_wreg_o = mem_wreg_i;
    assign mem_dreg_o = mem_re_i ? load_val : mem_wd_i;

`ifndef SYNTHESIS_NO_DEBUG
    assign debug_wb_pc = mem_debug_wb_pc;
`endif

endmodule
