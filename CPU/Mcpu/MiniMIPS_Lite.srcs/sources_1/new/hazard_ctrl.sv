`include "defines.v"

// 流水线冒险控制单元：统一协调 Load-Use 阻塞、inst_rom 结构冒险与分支误预测冲刷
module hazard_ctrl (
    // Load-Use 数据冒险检测（EXE 级为 load，ID 级依赖其目的寄存器）
    input  wire                 exe_is_load,
    input  wire [`REG_ADDR_BUS] exe_wa,
    input  wire                 id_use_rs,
    input  wire [`REG_ADDR_BUS] id_rs,
    input  wire                 id_use_rt,
    input  wire [`REG_ADDR_BUS] id_rt,

    // 结构冒险（MEM 级访问 inst_rom，抢占 IF 取指端口）
    input  wire                 if_struct_stall,

    // 控制冒险（EXE 级判定分支预测失败）
    input  wire                 mispredict,

    // 输出至各流水级的暂停与冲刷信号
    output wire                 stall_pc,
    output wire                 stall_ifid,
    output wire                 flush_ifid,
    output wire                 flush_idexe
);

    wire stall_load_use = exe_is_load && (exe_wa != `REG_NOP) &&
                          ((id_use_rs && (id_rs == exe_wa)) ||
                           (id_use_rt && (id_rt == exe_wa)));

    // 优先级：mispredict > stall_load_use > if_struct_stall
    // - mispredict 时：PC 跳转至正确目标，冲刷 IF/ID 和 ID/EXE
    // - stall_load_use 时：PC 暂停，IF/ID 保持，ID/EXE 插入 NOP 气泡
    // - 仅 if_struct_stall 时：PC 暂停，IF/ID 插入 NOP 气泡（ID/EXE 正常推进，等待 MEM 读完 inst_rom）
    assign stall_pc    = (~mispredict) && (stall_load_use || if_struct_stall);
    assign stall_ifid  = (~mispredict) && stall_load_use;
    assign flush_ifid  = mispredict || ((~stall_load_use) && if_struct_stall);
    assign flush_idexe = mispredict || stall_load_use;

endmodule
