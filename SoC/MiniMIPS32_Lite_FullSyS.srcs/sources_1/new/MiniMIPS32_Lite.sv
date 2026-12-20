`include "defines.v"

module MiniMIPS32_Lite (
    input  wire                  cpu_clk_50M,
    input  wire                  cpu_rst_n,

    // 指令存储器接口
    output wire [`INST_ADDR_BUS] iaddr,
    input  wire [`INST_BUS]      inst,

    // 数据存储器 / 外设总线接口
    output wire                  dce,
    output wire                  dwe,
    output wire                  dbyte,
    output wire [`WORD_BUS]      daddr,
    output wire [`WORD_BUS]      din,
    input  wire [`WORD_BUS]      dout,

    // 结构冒险暂停输入（MEM 级抢占 inst_rom 时由总线拉高）
    input  wire                  if_struct_stall,

    // 动态分支预测性能统计计数器输出
    output wire [`WORD_BUS]      perf_cycles,
    output wire [`WORD_BUS]      perf_branch_total,
    output wire [`WORD_BUS]      perf_branch_hit,
    output wire [`WORD_BUS]      perf_branch_miss
`ifndef SYNTHESIS_NO_DEBUG
    ,
    output wire [`INST_ADDR_BUS] debug_wb_pc,
    output wire                  debug_wb_rf_wen,
    output wire [`REG_ADDR_BUS]  debug_wb_rf_wnum,
    output wire [`WORD_BUS]      debug_wb_rf_wdata
`endif
);

    /*-------------------- 流水线内部互联信号 --------------------*/
    // IF 级与分支预测器
    wire [`INST_ADDR_BUS] pc;
    wire                  if_pred_taken;
    wire [`INST_ADDR_BUS] if_pred_target;

    // 冒险控制
    wire                  stall_pc;
    wire                  stall_ifid;
    wire                  flush_ifid;
    wire                  flush_idexe;

    // IF/ID -> ID
    wire [`INST_ADDR_BUS] id_pc_i;
    wire [`INST_BUS]      id_inst_i;
    wire                  id_pred_taken_i;
    wire [`INST_ADDR_BUS] id_pred_target_i;

    // ID <-> Regfile
    wire [`REG_ADDR_BUS]  ra1, ra2;
    wire [`REG_BUS]       rd1, rd2;

    // ID -> 冒险控制 & ID/EXE
    wire                  id_use_rs_o, id_use_rt_o;
    wire [`REG_ADDR_BUS]  id_rs_o, id_rt_o;
    wire [`ALUTYPE_BUS]   id_alutype_o;
    wire [`ALUOP_BUS]     id_aluop_o;
    wire [`REG_ADDR_BUS]  id_wa_o;
    wire                  id_wreg_o;
    wire [`REG_BUS]       id_src1_o, id_src2_o, id_rt_val_o;
    wire                  id_src1_is_reg_o, id_src2_is_reg_o;
    wire                  id_is_branch_o;
    wire [`INST_ADDR_BUS] id_branch_offset_o;
    wire [`INST_ADDR_BUS] id_pc_o;
    wire                  id_pred_taken_o;
    wire [`INST_ADDR_BUS] id_pred_target_o;
    wire                  id_mem_re_o, id_mem_we_o, id_mem_byte_o;

    // ID/EXE -> EXE
    wire [`ALUTYPE_BUS]   exe_alutype_i;
    wire [`ALUOP_BUS]     exe_aluop_i;
    wire [`REG_BUS]       exe_src1_i, exe_src2_i, exe_rt_val_i;
    wire [`REG_ADDR_BUS]  exe_rs_i, exe_rt_i;
    wire                  exe_src1_is_reg_i, exe_src2_is_reg_i;
    wire [`REG_ADDR_BUS]  exe_wa_i;
    wire                  exe_wreg_i;
    wire                  exe_is_branch_i;
    wire [`INST_ADDR_BUS] exe_branch_offset_i;
    wire [`INST_ADDR_BUS] exe_pc_i;
    wire                  exe_pred_taken_i;
    wire [`INST_ADDR_BUS] exe_pred_target_i;
    wire                  exe_mem_re_i, exe_mem_we_i, exe_mem_byte_i;

    // EXE -> 分支预测反馈 & EXE/MEM
    wire [`ALUOP_BUS]     exe_aluop_o;
    wire [`REG_ADDR_BUS]  exe_wa_o;
    wire                  exe_wreg_o;
    wire [`REG_BUS]       exe_wd_o;
    wire [`REG_BUS]       exe_din_o;
    wire                  exe_mem_re_o, exe_mem_we_o, exe_mem_byte_o;
    wire                  mispredict;
    wire [`INST_ADDR_BUS] correct_next_pc;
    wire                  bp_update_en;
    wire [`INST_ADDR_BUS] bp_update_pc;
    wire                  bp_actual_taken;
    wire [`INST_ADDR_BUS] bp_actual_target;

    // EXE/MEM -> MEM
    wire [`ALUOP_BUS]     mem_aluop_i;
    wire [`REG_ADDR_BUS]  mem_wa_i;
    wire                  mem_wreg_i;
    wire [`REG_BUS]       mem_wd_i;
    wire [`REG_BUS]       mem_din_i;
    wire                  mem_re_i, mem_we_i, mem_byte_i;

    // MEM -> MEM/WB & EXE 前推
    wire [`REG_ADDR_BUS]  mem_wa_o;
    wire                  mem_wreg_o;
    wire [`REG_BUS]       mem_dreg_o;

    // MEM/WB -> WB
    wire [`REG_ADDR_BUS]  wb_wa_i;
    wire                  wb_wreg_i;
    wire [`REG_BUS]       wb_dreg_i;

    // WB -> Regfile & EXE 前推
    wire [`REG_ADDR_BUS]  wb_wa_o;
    wire                  wb_wreg_o;
    wire [`REG_BUS]       wb_wd_o;

`ifndef SYNTHESIS_NO_DEBUG
    wire [`INST_ADDR_BUS] if_debug_wb_pc;
    wire [`INST_ADDR_BUS] id_debug_wb_pc_i, id_debug_wb_pc_o;
    wire [`INST_ADDR_BUS] exe_debug_wb_pc_i, exe_debug_wb_pc_o;
    wire [`INST_ADDR_BUS] mem_debug_wb_pc_i, mem_debug_wb_pc_o;
    wire [`INST_ADDR_BUS] wb_debug_wb_pc_i;
`endif

    /*-------------------- 动态分支预测器 --------------------*/
    branch_predictor bp0 (
        .cpu_clk_50M       (cpu_clk_50M),
        .cpu_rst_n         (cpu_rst_n),
        .if_pc             (pc),
        .pred_taken        (if_pred_taken),
        .pred_target       (if_pred_target),
        .bp_update_en      (bp_update_en),
        .bp_update_pc      (bp_update_pc),
        .bp_actual_taken   (bp_actual_taken),
        .bp_actual_target  (bp_actual_target),
        .bp_mispredict     (mispredict),
        .perf_cycles       (perf_cycles),
        .perf_branch_total (perf_branch_total),
        .perf_branch_hit   (perf_branch_hit),
        .perf_branch_miss  (perf_branch_miss)
    );

    /*-------------------- 冒险控制单元 --------------------*/
    hazard_ctrl hazard_ctrl0 (
        .exe_is_load     (exe_mem_re_i),
        .exe_wa          (exe_wa_i),
        .id_use_rs       (id_use_rs_o),
        .id_rs           (id_rs_o),
        .id_use_rt       (id_use_rt_o),
        .id_rt           (id_rt_o),
        .if_struct_stall (if_struct_stall),
        .mispredict      (mispredict),
        .stall_pc        (stall_pc),
        .stall_ifid      (stall_ifid),
        .flush_ifid      (flush_ifid),
        .flush_idexe     (flush_idexe)
    );

    /*-------------------- IF 阶段 --------------------*/
    if_stage if_stage0 (
        .cpu_clk_50M     (cpu_clk_50M),
        .cpu_rst_n       (cpu_rst_n),
        .stall_pc        (stall_pc),
        .mispredict      (mispredict),
        .correct_next_pc (correct_next_pc),
        .pred_taken      (if_pred_taken),
        .pred_target     (if_pred_target),
        .pc              (pc)
`ifndef SYNTHESIS_NO_DEBUG
        ,
        .debug_wb_pc     (if_debug_wb_pc)
`endif
    );
    assign iaddr = pc;

    /*-------------------- IF/ID 流水寄存器 --------------------*/
    ifid_reg ifid_reg0 (
        .cpu_clk_50M    (cpu_clk_50M),
        .cpu_rst_n      (cpu_rst_n),
        .stall_ifid     (stall_ifid),
        .flush_ifid     (flush_ifid),
        .if_pc          (pc),
        .inst           (inst),
        .if_pred_taken  (if_pred_taken),
        .if_pred_target (if_pred_target),
        .id_pc          (id_pc_i),
        .id_inst        (id_inst_i),
        .id_pred_taken  (id_pred_taken_i),
        .id_pred_target (id_pred_target_i)
`ifndef SYNTHESIS_NO_DEBUG
        ,
        .if_debug_wb_pc (if_debug_wb_pc),
        .id_debug_wb_pc (id_debug_wb_pc_i)
`endif
    );

    /*-------------------- ID 阶段与通用寄存器堆 --------------------*/
    id_stage id_stage0 (
        .id_pc_i            (id_pc_i),
        .id_inst_i          (id_inst_i),
        .id_pred_taken_i    (id_pred_taken_i),
        .id_pred_target_i   (id_pred_target_i),
        .rd1                (rd1),
        .rd2                (rd2),
        .ra1                (ra1),
        .ra2                (ra2),
        .id_use_rs_o        (id_use_rs_o),
        .id_rs_o            (id_rs_o),
        .id_use_rt_o        (id_use_rt_o),
        .id_rt_o            (id_rt_o),
        .id_alutype_o       (id_alutype_o),
        .id_aluop_o         (id_aluop_o),
        .id_wa_o            (id_wa_o),
        .id_wreg_o          (id_wreg_o),
        .id_src1_o          (id_src1_o),
        .id_src2_o          (id_src2_o),
        .id_rt_val_o        (id_rt_val_o),
        .id_src1_is_reg_o   (id_src1_is_reg_o),
        .id_src2_is_reg_o   (id_src2_is_reg_o),
        .id_is_branch_o     (id_is_branch_o),
        .id_branch_offset_o (id_branch_offset_o),
        .id_pc_o            (id_pc_o),
        .id_pred_taken_o    (id_pred_taken_o),
        .id_pred_target_o   (id_pred_target_o),
        .id_mem_re_o        (id_mem_re_o),
        .id_mem_we_o        (id_mem_we_o),
        .id_mem_byte_o      (id_mem_byte_o)
`ifndef SYNTHESIS_NO_DEBUG
        ,
        .id_debug_wb_pc     (id_debug_wb_pc_i),
        .debug_wb_pc        (id_debug_wb_pc_o)
`endif
    );

    regfile regfile0 (
        .cpu_clk_50M (cpu_clk_50M),
        .cpu_rst_n   (cpu_rst_n),
        .we          (wb_wreg_o),
        .wa          (wb_wa_o),
        .wd          (wb_wd_o),
        .ra1         (ra1),
        .rd1         (rd1),
        .ra2         (ra2),
        .rd2         (rd2)
    );

    /*-------------------- ID/EXE 流水寄存器 --------------------*/
    idexe_reg idexe_reg0 (
        .cpu_clk_50M       (cpu_clk_50M),
        .cpu_rst_n         (cpu_rst_n),
        .flush_idexe       (flush_idexe),
        .id_alutype        (id_alutype_o),
        .id_aluop          (id_aluop_o),
        .id_src1           (id_src1_o),
        .id_src2           (id_src2_o),
        .id_rt_val         (id_rt_val_o),
        .id_rs             (id_rs_o),
        .id_rt             (id_rt_o),
        .id_src1_is_reg    (id_src1_is_reg_o),
        .id_src2_is_reg    (id_src2_is_reg_o),
        .id_wa             (id_wa_o),
        .id_wreg           (id_wreg_o),
        .id_is_branch      (id_is_branch_o),
        .id_branch_offset  (id_branch_offset_o),
        .id_pc             (id_pc_o),
        .id_pred_taken     (id_pred_taken_o),
        .id_pred_target    (id_pred_target_o),
        .id_mem_re         (id_mem_re_o),
        .id_mem_we         (id_mem_we_o),
        .id_mem_byte       (id_mem_byte_o),
        .exe_alutype       (exe_alutype_i),
        .exe_aluop         (exe_aluop_i),
        .exe_src1          (exe_src1_i),
        .exe_src2          (exe_src2_i),
        .exe_rt_val        (exe_rt_val_i),
        .exe_rs            (exe_rs_i),
        .exe_rt            (exe_rt_i),
        .exe_src1_is_reg   (exe_src1_is_reg_i),
        .exe_src2_is_reg   (exe_src2_is_reg_i),
        .exe_wa            (exe_wa_i),
        .exe_wreg          (exe_wreg_i),
        .exe_is_branch     (exe_is_branch_i),
        .exe_branch_offset (exe_branch_offset_i),
        .exe_pc            (exe_pc_i),
        .exe_pred_taken    (exe_pred_taken_i),
        .exe_pred_target   (exe_pred_target_i),
        .exe_mem_re        (exe_mem_re_i),
        .exe_mem_we        (exe_mem_we_i),
        .exe_mem_byte      (exe_mem_byte_i)
`ifndef SYNTHESIS_NO_DEBUG
        ,
        .id_debug_wb_pc    (id_debug_wb_pc_o),
        .exe_debug_wb_pc   (exe_debug_wb_pc_i)
`endif
    );

    /*-------------------- EXE 阶段 --------------------*/
    exe_stage exe_stage0 (
        .exe_alutype_i       (exe_alutype_i),
        .exe_aluop_i         (exe_aluop_i),
        .exe_src1_i          (exe_src1_i),
        .exe_src2_i          (exe_src2_i),
        .exe_rt_val_i        (exe_rt_val_i),
        .exe_rs_i            (exe_rs_i),
        .exe_rt_i            (exe_rt_i),
        .exe_src1_is_reg_i   (exe_src1_is_reg_i),
        .exe_src2_is_reg_i   (exe_src2_is_reg_i),
        .exe_wa_i            (exe_wa_i),
        .exe_wreg_i          (exe_wreg_i),
        .exe_is_branch_i     (exe_is_branch_i),
        .exe_branch_offset_i (exe_branch_offset_i),
        .exe_pc_i            (exe_pc_i),
        .exe_pred_taken_i    (exe_pred_taken_i),
        .exe_pred_target_i   (exe_pred_target_i),
        .exe_mem_re_i        (exe_mem_re_i),
        .exe_mem_we_i        (exe_mem_we_i),
        .exe_mem_byte_i      (exe_mem_byte_i),
        .mem_fwd_wreg_i      (mem_wreg_o),
        .mem_fwd_wa_i        (mem_wa_o),
        .mem_fwd_wd_i        (mem_dreg_o),
        .wb_fwd_wreg_i       (wb_wreg_o),
        .wb_fwd_wa_i         (wb_wa_o),
        .wb_fwd_wd_i         (wb_wd_o),
        .exe_aluop_o         (exe_aluop_o),
        .exe_wa_o            (exe_wa_o),
        .exe_wreg_o          (exe_wreg_o),
        .exe_wd_o            (exe_wd_o),
        .exe_din_o           (exe_din_o),
        .exe_mem_re_o        (exe_mem_re_o),
        .exe_mem_we_o        (exe_mem_we_o),
        .exe_mem_byte_o      (exe_mem_byte_o),
        .mispredict_o        (mispredict),
        .correct_next_pc_o   (correct_next_pc),
        .bp_update_en_o      (bp_update_en),
        .bp_update_pc_o      (bp_update_pc),
        .bp_actual_taken_o   (bp_actual_taken),
        .bp_actual_target_o  (bp_actual_target)
`ifndef SYNTHESIS_NO_DEBUG
        ,
        .exe_debug_wb_pc     (exe_debug_wb_pc_i),
        .debug_wb_pc         (exe_debug_wb_pc_o)
`endif
    );

    /*-------------------- EXE/MEM 流水寄存器 --------------------*/
    exemem_reg exemem_reg0 (
        .cpu_clk_50M     (cpu_clk_50M),
        .cpu_rst_n       (cpu_rst_n),
        .exe_aluop       (exe_aluop_o),
        .exe_wa          (exe_wa_o),
        .exe_wreg        (exe_wreg_o),
        .exe_wd          (exe_wd_o),
        .exe_din         (exe_din_o),
        .exe_mem_re      (exe_mem_re_o),
        .exe_mem_we      (exe_mem_we_o),
        .exe_mem_byte    (exe_mem_byte_o),
        .mem_aluop       (mem_aluop_i),
        .mem_wa          (mem_wa_i),
        .mem_wreg        (mem_wreg_i),
        .mem_wd          (mem_wd_i),
        .mem_din         (mem_din_i),
        .mem_re          (mem_re_i),
        .mem_we          (mem_we_i),
        .mem_byte        (mem_byte_i)
`ifndef SYNTHESIS_NO_DEBUG
        ,
        .exe_debug_wb_pc (exe_debug_wb_pc_o),
        .mem_debug_wb_pc (mem_debug_wb_pc_i)
`endif
    );

    /*-------------------- MEM 阶段 --------------------*/
    mem_stage mem_stage0 (
        .mem_aluop_i     (mem_aluop_i),
        .mem_wa_i        (mem_wa_i),
        .mem_wreg_i      (mem_wreg_i),
        .mem_wd_i        (mem_wd_i),
        .mem_din_i       (mem_din_i),
        .mem_re_i        (mem_re_i),
        .mem_we_i        (mem_we_i),
        .mem_byte_i      (mem_byte_i),
        .dce             (dce),
        .dwe             (dwe),
        .dbyte           (dbyte),
        .daddr           (daddr),
        .din             (din),
        .dout            (dout),
        .mem_wa_o        (mem_wa_o),
        .mem_wreg_o      (mem_wreg_o),
        .mem_dreg_o      (mem_dreg_o)
`ifndef SYNTHESIS_NO_DEBUG
        ,
        .mem_debug_wb_pc (mem_debug_wb_pc_i),
        .debug_wb_pc     (mem_debug_wb_pc_o)
`endif
    );

    /*-------------------- MEM/WB 流水寄存器 --------------------*/
    memwb_reg memwb_reg0 (
        .cpu_clk_50M     (cpu_clk_50M),
        .cpu_rst_n       (cpu_rst_n),
        .mem_wa          (mem_wa_o),
        .mem_wreg        (mem_wreg_o),
        .mem_dreg        (mem_dreg_o),
        .wb_wa           (wb_wa_i),
        .wb_wreg         (wb_wreg_i),
        .wb_dreg         (wb_dreg_i)
`ifndef SYNTHESIS_NO_DEBUG
        ,
        .mem_debug_wb_pc (mem_debug_wb_pc_o),
        .wb_debug_wb_pc  (wb_debug_wb_pc_i)
`endif
    );

    /*-------------------- WB 阶段 --------------------*/
    wb_stage wb_stage0 (
        .wb_wa_i           (wb_wa_i),
        .wb_wreg_i         (wb_wreg_i),
        .wb_dreg_i         (wb_dreg_i),
        .wb_wa_o           (wb_wa_o),
        .wb_wreg_o         (wb_wreg_o),
        .wb_wd_o           (wb_wd_o)
`ifndef SYNTHESIS_NO_DEBUG
        ,
        .wb_debug_wb_pc    (wb_debug_wb_pc_i),
        .debug_wb_pc       (debug_wb_pc),
        .debug_wb_rf_wen   (debug_wb_rf_wen),
        .debug_wb_rf_wnum  (debug_wb_rf_wnum),
        .debug_wb_rf_wdata (debug_wb_rf_wdata)
`endif
    );

endmodule
