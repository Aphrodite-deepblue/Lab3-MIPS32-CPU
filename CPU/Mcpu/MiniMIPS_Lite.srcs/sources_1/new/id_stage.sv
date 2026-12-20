`include "defines.v"

module id_stage (
    // 来自 IF/ID 的 PC、指令与分支预测信息
    input  wire [`INST_ADDR_BUS] id_pc_i,
    input  wire [`INST_BUS]      id_inst_i,
    input  wire                  id_pred_taken_i,
    input  wire [`INST_ADDR_BUS] id_pred_target_i,

    // 来自通用寄存器堆的读出数据
    input  wire [`REG_BUS]       rd1,
    input  wire [`REG_BUS]       rd2,

    // 送至通用寄存器堆的读地址
    output wire [`REG_ADDR_BUS]  ra1,
    output wire [`REG_ADDR_BUS]  ra2,

    // 送至冒险检测单元的源寄存器使用信息
    output wire                  id_use_rs_o,
    output wire [`REG_ADDR_BUS]  id_rs_o,
    output wire                  id_use_rt_o,
    output wire [`REG_ADDR_BUS]  id_rt_o,

    // 送至执行阶段的译码结果与操作数
    output wire [`ALUTYPE_BUS]   id_alutype_o,
    output reg  [`ALUOP_BUS]     id_aluop_o,
    output wire [`REG_ADDR_BUS]  id_wa_o,
    output wire                  id_wreg_o,
    output wire [`REG_BUS]       id_src1_o,
    output wire [`REG_BUS]       id_src2_o,
    output wire [`REG_BUS]       id_rt_val_o,
    output wire                  id_src1_is_reg_o,
    output wire                  id_src2_is_reg_o,

    // 分支与访存控制信息
    output wire                  id_is_branch_o,
    output wire [`INST_ADDR_BUS] id_branch_offset_o,
    output wire [`INST_ADDR_BUS] id_pc_o,
    output wire                  id_pred_taken_o,
    output wire [`INST_ADDR_BUS] id_pred_target_o,
    output wire                  id_mem_re_o,
    output wire                  id_mem_we_o,
    output wire                  id_mem_byte_o
`ifndef SYNTHESIS_NO_DEBUG
    ,
    input  wire [`INST_ADDR_BUS] id_debug_wb_pc,
    output wire [`INST_ADDR_BUS] debug_wb_pc
`endif
);

    // 根据小端模式组织 32 位指令字
    wire [`INST_BUS] id_inst = {id_inst_i[7:0], id_inst_i[15:8], id_inst_i[23:16], id_inst_i[31:24]};

    // 提取 MIPS32 指令各字段
    wire [5:0]  op   = id_inst[31:26];
    wire [4:0]  rs   = id_inst[25:21];
    wire [4:0]  rt   = id_inst[20:16];
    wire [4:0]  rd   = id_inst[15:11];
    wire [4:0]  sa   = id_inst[10: 6];
    wire [5:0]  func = id_inst[5 : 0];
    wire [15:0] imm  = id_inst[15: 0];

    /*-------------------- 第一级译码：识别全部 18 条指令 --------------------*/
    wire inst_reg   = (op == 6'b000000);
    wire inst_addu  = inst_reg && (func == 6'b100001);
    wire inst_sub   = inst_reg && (func == 6'b100010);
    wire inst_and   = inst_reg && (func == 6'b100100);
    wire inst_or    = inst_reg && (func == 6'b100101);
    wire inst_xor   = inst_reg && (func == 6'b100110);
    wire inst_sll   = inst_reg && (func == 6'b000000);
    wire inst_srlv  = inst_reg && (func == 6'b000110);

    wire inst_addiu = (op == 6'b001001);
    wire inst_andi  = (op == 6'b001100);
    wire inst_ori   = (op == 6'b001101);
    wire inst_lui   = (op == 6'b001111);
    wire inst_beq   = (op == 6'b000100);
    wire inst_bne   = (op == 6'b000101);
    wire inst_bltz  = (op == 6'b000001) && (rt == 5'b00000);
    wire inst_lb    = (op == 6'b100000);
    wire inst_lw    = (op == 6'b100011);
    wire inst_sb    = (op == 6'b101000);
    wire inst_sw    = (op == 6'b101011);

    /*-------------------- 第二级译码：生成操作类型与内部操作码 --------------------*/
    wire is_arith  = inst_addu | inst_sub | inst_addiu | inst_lb | inst_lw | inst_sb | inst_sw;
    wire is_logic  = inst_and | inst_andi | inst_or | inst_ori | inst_xor | inst_lui;
    wire is_shift  = inst_sll | inst_srlv;
    wire is_branch = inst_beq | inst_bne | inst_bltz;

    assign id_alutype_o = is_arith  ? `ARITH  :
                          is_logic  ? `LOGIC  :
                          is_shift  ? `SHIFT  :
                          is_branch ? `BRANCH : `NOP;

    always @(*) begin
        if      (inst_addu)  id_aluop_o = `MINIMIPS32_ADDU;
        else if (inst_sub)   id_aluop_o = `MINIMIPS32_SUB;
        else if (inst_addiu) id_aluop_o = `MINIMIPS32_ADDIU;
        else if (inst_lui)   id_aluop_o = `MINIMIPS32_LUI;
        else if (inst_and)   id_aluop_o = `MINIMIPS32_AND;
        else if (inst_andi)  id_aluop_o = `MINIMIPS32_ANDI;
        else if (inst_or)    id_aluop_o = `MINIMIPS32_OR;
        else if (inst_ori)   id_aluop_o = `MINIMIPS32_ORI;
        else if (inst_xor)   id_aluop_o = `MINIMIPS32_XOR;
        else if (inst_sll)   id_aluop_o = `MINIMIPS32_SLL;
        else if (inst_srlv)  id_aluop_o = `MINIMIPS32_SRLV;
        else if (inst_beq)   id_aluop_o = `MINIMIPS32_BEQ;
        else if (inst_bne)   id_aluop_o = `MINIMIPS32_BNE;
        else if (inst_bltz)  id_aluop_o = `MINIMIPS32_BLTZ;
        else if (inst_lb)    id_aluop_o = `MINIMIPS32_LB;
        else if (inst_lw)    id_aluop_o = `MINIMIPS32_LW;
        else if (inst_sb)    id_aluop_o = `MINIMIPS32_SB;
        else if (inst_sw)    id_aluop_o = `MINIMIPS32_SW;
        else                 id_aluop_o = `MINIMIPS32_NOP;
    end

    // 目的寄存器与写使能（对 $zero 的写操作统一屏蔽为 wreg=0）
    wire dst_is_rd = inst_addu | inst_sub | inst_and | inst_or | inst_xor | inst_sll | inst_srlv;
    wire wreg_raw  = dst_is_rd | inst_addiu | inst_andi | inst_ori | inst_lui | inst_lb | inst_lw;
    wire [`REG_ADDR_BUS] wa_raw = dst_is_rd ? rd : rt;

    assign id_wa_o   = wreg_raw ? wa_raw : `REG_NOP;
    assign id_wreg_o = wreg_raw && (wa_raw != `REG_NOP);

    // 通用寄存器读端口地址与源操作数使用标记
    assign ra1 = rs;
    assign ra2 = rt;

    assign id_rs_o = rs;
    assign id_rt_o = rt;

    assign id_use_rs_o = inst_addu | inst_sub | inst_and | inst_or | inst_xor | inst_srlv |
                         inst_addiu | inst_andi | inst_ori |
                         inst_beq | inst_bne | inst_bltz |
                         inst_lb | inst_lw | inst_sb | inst_sw;

    assign id_use_rt_o = inst_addu | inst_sub | inst_and | inst_or | inst_xor | inst_sll | inst_srlv |
                         inst_beq | inst_bne | inst_sb | inst_sw;

    assign id_src1_is_reg_o = id_use_rs_o;
    assign id_src2_is_reg_o = inst_addu | inst_sub | inst_and | inst_or | inst_xor |
                              inst_sll | inst_srlv | inst_beq | inst_bne;

    // 立即数扩展
    wire [`REG_BUS] imm_sext = {{16{imm[15]}}, imm};
    wire [`REG_BUS] imm_zext = {16'h0000, imm};
    wire [`REG_BUS] imm_lui  = {imm, 16'h0000};

    // 源操作数选择（sll 的 src1 为移位量 sa；lui 的 src2 为 imm<<16）
    assign id_src1_o   = inst_sll ? {27'b0, sa} :
                         inst_lui ? `ZERO_WORD  : rd1;

    assign id_src2_o   = id_src2_is_reg_o        ? rd2        :
                         inst_lui                ? imm_lui    :
                         (inst_andi | inst_ori)  ? imm_zext   :
                         inst_bltz               ? `ZERO_WORD : imm_sext;

    assign id_rt_val_o = rd2;

    // 分支与访存控制信号
    assign id_is_branch_o     = is_branch;
    assign id_branch_offset_o = {{14{imm[15]}}, imm, 2'b00};
    assign id_pc_o            = id_pc_i;
    assign id_pred_taken_o    = id_pred_taken_i;
    assign id_pred_target_o   = id_pred_target_i;

    assign id_mem_re_o   = inst_lw | inst_lb;
    assign id_mem_we_o   = inst_sw | inst_sb;
    assign id_mem_byte_o = inst_lb | inst_sb;

`ifndef SYNTHESIS_NO_DEBUG
    assign debug_wb_pc = id_debug_wb_pc;
`endif

endmodule
