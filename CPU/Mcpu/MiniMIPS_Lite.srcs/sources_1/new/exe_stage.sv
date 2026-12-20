`include "defines.v"

module exe_stage (
    // 来自 ID/EXE 流水寄存器
    input  wire [`ALUTYPE_BUS]   exe_alutype_i,
    input  wire [`ALUOP_BUS]     exe_aluop_i,
    input  wire [`REG_BUS]       exe_src1_i,
    input  wire [`REG_BUS]       exe_src2_i,
    input  wire [`REG_BUS]       exe_rt_val_i,
    input  wire [`REG_ADDR_BUS]  exe_rs_i,
    input  wire [`REG_ADDR_BUS]  exe_rt_i,
    input  wire                  exe_src1_is_reg_i,
    input  wire                  exe_src2_is_reg_i,
    input  wire [`REG_ADDR_BUS]  exe_wa_i,
    input  wire                  exe_wreg_i,
    input  wire                  exe_is_branch_i,
    input  wire [`INST_ADDR_BUS] exe_branch_offset_i,
    input  wire [`INST_ADDR_BUS] exe_pc_i,
    input  wire                  exe_pred_taken_i,
    input  wire [`INST_ADDR_BUS] exe_pred_target_i,
    input  wire                  exe_mem_re_i,
    input  wire                  exe_mem_we_i,
    input  wire                  exe_mem_byte_i,

    // 数据前推输入（MEM 级优先于 WB 级）
    input  wire                  mem_fwd_wreg_i,
    input  wire [`REG_ADDR_BUS]  mem_fwd_wa_i,
    input  wire [`REG_BUS]       mem_fwd_wd_i,
    input  wire                  wb_fwd_wreg_i,
    input  wire [`REG_ADDR_BUS]  wb_fwd_wa_i,
    input  wire [`REG_BUS]       wb_fwd_wd_i,

    // 输出至 EXE/MEM 流水寄存器
    output wire [`ALUOP_BUS]     exe_aluop_o,
    output wire [`REG_ADDR_BUS]  exe_wa_o,
    output wire                  exe_wreg_o,
    output wire [`REG_BUS]       exe_wd_o,
    output wire [`REG_BUS]       exe_din_o,
    output wire                  exe_mem_re_o,
    output wire                  exe_mem_we_o,
    output wire                  exe_mem_byte_o,

    // 分支判定与动态预测器反馈输出
    output wire                  mispredict_o,
    output wire [`INST_ADDR_BUS] correct_next_pc_o,
    output wire                  bp_update_en_o,
    output wire [`INST_ADDR_BUS] bp_update_pc_o,
    output wire                  bp_actual_taken_o,
    output wire [`INST_ADDR_BUS] bp_actual_target_o
`ifndef SYNTHESIS_NO_DEBUG
    ,
    input  wire [`INST_ADDR_BUS] exe_debug_wb_pc,
    output wire [`INST_ADDR_BUS] debug_wb_pc
`endif
);

    /*-------------------- 数据前推多路选择 --------------------*/
    wire [`REG_BUS] fwd_rs =
        (mem_fwd_wreg_i && (mem_fwd_wa_i != `REG_NOP) && (mem_fwd_wa_i == exe_rs_i)) ? mem_fwd_wd_i :
        (wb_fwd_wreg_i  && (wb_fwd_wa_i  != `REG_NOP) && (wb_fwd_wa_i  == exe_rs_i)) ? wb_fwd_wd_i  :
                                                                                       exe_src1_i;

    wire [`REG_BUS] fwd_rt =
        (mem_fwd_wreg_i && (mem_fwd_wa_i != `REG_NOP) && (mem_fwd_wa_i == exe_rt_i)) ? mem_fwd_wd_i :
        (wb_fwd_wreg_i  && (wb_fwd_wa_i  != `REG_NOP) && (wb_fwd_wa_i  == exe_rt_i)) ? wb_fwd_wd_i  :
                                                                                       exe_rt_val_i;

    wire [`REG_BUS] op1 = exe_src1_is_reg_i ? fwd_rs : exe_src1_i;
    wire [`REG_BUS] op2 = exe_src2_is_reg_i ? fwd_rt : exe_src2_i;

    /*-------------------- ALU / 逻辑 / 移位运算 --------------------*/
    reg [`REG_BUS] arithres;
    reg [`REG_BUS] logicres;
    reg [`REG_BUS] shiftres;

    always @(*) begin
        case (exe_aluop_i)
            `MINIMIPS32_ADDU,
            `MINIMIPS32_ADDIU,
            `MINIMIPS32_LW,
            `MINIMIPS32_SW,
            `MINIMIPS32_LB,
            `MINIMIPS32_SB:    arithres = op1 + op2;
            `MINIMIPS32_SUB:   arithres = op1 - op2;
            default:           arithres = `ZERO_WORD;
        endcase
    end

    always @(*) begin
        case (exe_aluop_i)
            `MINIMIPS32_AND,
            `MINIMIPS32_ANDI:  logicres = op1 & op2;
            `MINIMIPS32_OR,
            `MINIMIPS32_ORI:   logicres = op1 | op2;
            `MINIMIPS32_XOR:   logicres = op1 ^ op2;
            `MINIMIPS32_LUI:   logicres = op2;
            default:           logicres = `ZERO_WORD;
        endcase
    end

    always @(*) begin
        case (exe_aluop_i)
            `MINIMIPS32_SLL:   shiftres = op2 << op1[4:0];
            `MINIMIPS32_SRLV:  shiftres = op2 >> op1[4:0];
            default:           shiftres = `ZERO_WORD;
        endcase
    end

    assign exe_wd_o = (exe_alutype_i == `ARITH) ? arithres :
                      (exe_alutype_i == `LOGIC) ? logicres :
                      (exe_alutype_i == `SHIFT) ? shiftres : `ZERO_WORD;

    // 写内存数据（已前推的 rt 值）
    assign exe_din_o = fwd_rt;

    /*-------------------- 分支判定与误预测检测 --------------------*/
    reg actual_taken;
    always @(*) begin
        case (exe_aluop_i)
            `MINIMIPS32_BEQ:  actual_taken = (op1 == op2);
            `MINIMIPS32_BNE:  actual_taken = (op1 != op2);
            `MINIMIPS32_BLTZ: actual_taken = op1[31]; // 有符号数 < 0 等价于符号位为 1
            default:          actual_taken = 1'b0;
        endcase
    end

    wire [`INST_ADDR_BUS] pc_plus4      = exe_pc_i + 32'd4;
    wire [`INST_ADDR_BUS] actual_target = pc_plus4 + exe_branch_offset_i;

    assign correct_next_pc_o  = actual_taken ? actual_target : pc_plus4;
    assign mispredict_o       = exe_is_branch_i &&
                                ((actual_taken != exe_pred_taken_i) ||
                                 (actual_taken && (actual_target != exe_pred_target_i)));

    assign bp_update_en_o     = exe_is_branch_i;
    assign bp_update_pc_o     = exe_pc_i;
    assign bp_actual_taken_o  = actual_taken;
    assign bp_actual_target_o = actual_target;

    /*-------------------- 透传控制信号至 EXE/MEM --------------------*/
    assign exe_aluop_o    = exe_aluop_i;
    assign exe_wa_o       = exe_wa_i;
    assign exe_wreg_o     = exe_wreg_i;
    assign exe_mem_re_o   = exe_mem_re_i;
    assign exe_mem_we_o   = exe_mem_we_i;
    assign exe_mem_byte_o = exe_mem_byte_i;

`ifndef SYNTHESIS_NO_DEBUG
    assign debug_wb_pc = exe_debug_wb_pc;
`endif

endmodule
