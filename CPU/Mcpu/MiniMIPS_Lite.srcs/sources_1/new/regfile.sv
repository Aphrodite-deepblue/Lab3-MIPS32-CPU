`include "defines.v"

module regfile (
    input  wire                  cpu_clk_50M,
    input  wire                  cpu_rst_n,

    // 写端口（来自 WB 阶段）
    input  wire [`REG_ADDR_BUS]  wa,
    input  wire [`REG_BUS]       wd,
    input  wire                  we,

    // 读端口 1
    input  wire [`REG_ADDR_BUS]  ra1,
    output reg  [`REG_BUS]       rd1,

    // 读端口 2
    input  wire [`REG_ADDR_BUS]  ra2,
    output reg  [`REG_BUS]       rd2
);

    reg [`REG_BUS] regs [0:`REG_NUM-1];

    integer i;
    always @(posedge cpu_clk_50M) begin
        if (cpu_rst_n == `RST_ENABLE) begin
            for (i = 0; i < `REG_NUM; i = i + 1) begin
                regs[i] <= `ZERO_WORD;
            end
        end else begin
            if ((we == `WRITE_ENABLE) && (wa != `REG_NOP)) begin
                regs[wa] <= wd;
            end
        end
    end

    // 读端口 1（含 WB -> ID 同周期内部旁路）
    always @(*) begin
        if (cpu_rst_n == `RST_ENABLE)
            rd1 = `ZERO_WORD;
        else if (ra1 == `REG_NOP)
            rd1 = `ZERO_WORD;
        else if ((we == `WRITE_ENABLE) && (wa == ra1))
            rd1 = wd;
        else
            rd1 = regs[ra1];
    end

    // 读端口 2（含 WB -> ID 同周期内部旁路）
    always @(*) begin
        if (cpu_rst_n == `RST_ENABLE)
            rd2 = `ZERO_WORD;
        else if (ra2 == `REG_NOP)
            rd2 = `ZERO_WORD;
        else if ((we == `WRITE_ENABLE) && (wa == ra2))
            rd2 = wd;
        else
            rd2 = regs[ra2];
    end

endmodule
