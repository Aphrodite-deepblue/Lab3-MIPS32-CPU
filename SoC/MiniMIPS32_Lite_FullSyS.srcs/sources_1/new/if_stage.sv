`include "defines.v"

module if_stage (
    input  wire                  cpu_clk_50M,
    input  wire                  cpu_rst_n,

    // 冒险与分支预测控制
    input  wire                  stall_pc,
    input  wire                  mispredict,
    input  wire [`INST_ADDR_BUS] correct_next_pc,
    input  wire                  pred_taken,
    input  wire [`INST_ADDR_BUS] pred_target,

    output reg  [`INST_ADDR_BUS] pc
`ifndef SYNTHESIS_NO_DEBUG
    ,
    output wire [`INST_ADDR_BUS] debug_wb_pc
`endif
);

    wire [`INST_ADDR_BUS] pc_plus4 = pc + 32'd4;
    wire [`INST_ADDR_BUS] pc_next  = mispredict ? correct_next_pc :
                                     pred_taken ? pred_target     :
                                                  pc_plus4;

    always @(posedge cpu_clk_50M) begin
        if (cpu_rst_n == `RST_ENABLE) begin
            pc <= `PC_INIT;
        end else if (!stall_pc) begin
            pc <= pc_next;
        end
    end

`ifndef SYNTHESIS_NO_DEBUG
    assign debug_wb_pc = pc;
`endif

endmodule
