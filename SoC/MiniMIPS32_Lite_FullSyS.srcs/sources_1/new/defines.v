`timescale 1ns / 1ns
`define SYNTHESIS_NO_DEBUG                  // SoC 上板综合关闭 debug_wb_* 调试端口

/*------------------- 全局参数 -------------------*/
`define RST_ENABLE      1'b0                // 复位信号有效（低有效）
`define RST_DISABLE     1'b1                // 复位信号无效
`define ZERO_WORD       32'h00000000        // 32位零值
`define WRITE_ENABLE    1'b1                // 写使能
`define WRITE_DISABLE   1'b0                // 禁止写
`define READ_ENABLE     1'b1                // 读使能
`define READ_DISABLE    1'b0                // 禁止读
`define ALUOP_BUS       7 : 0               // 内部操作码宽度
`define ALUTYPE_BUS     2 : 0               // 操作类型宽度
`define TRUE_V          1'b1                // 逻辑真
`define FALSE_V         1'b0                // 逻辑假
`define WORD_BUS        31: 0               // 32位字宽
`define DOUBLE_REG_BUS  63: 0               // 64位宽
`define BSEL_BUS        3 : 0               // 字节选择信号宽度
`define PC_INIT         32'h80000000        // 复位后初始PC值

/*------------------- 指令字参数 -------------------*/
`define INST_ADDR_BUS   31: 0               // 指令地址宽度
`define INST_BUS        31: 0               // 指令字宽度

// 操作类型 alutype
`define NOP             3'b000
`define ARITH           3'b001
`define LOGIC           3'b010
`define MOVE            3'b011
`define SHIFT           3'b100
`define BRANCH          3'b101

// 内部操作码 aluop（覆盖第10组全部17条指令 + 框架保留and）
`define MINIMIPS32_NOP             8'h00
`define MINIMIPS32_LUI             8'h05
`define MINIMIPS32_SLL             8'h11
`define MINIMIPS32_SRLV            8'h12
`define MINIMIPS32_ADDU            8'h18
`define MINIMIPS32_ADDIU           8'h19
`define MINIMIPS32_SUB             8'h1A
`define MINIMIPS32_AND             8'h1C
`define MINIMIPS32_ORI             8'h1D
`define MINIMIPS32_ANDI            8'h1E
`define MINIMIPS32_OR              8'h1F
`define MINIMIPS32_XOR             8'h20
`define MINIMIPS32_BEQ             8'h30
`define MINIMIPS32_BNE             8'h31
`define MINIMIPS32_BLTZ            8'h32
`define MINIMIPS32_LB              8'h90
`define MINIMIPS32_LW              8'h92
`define MINIMIPS32_SB              8'h98
`define MINIMIPS32_SW              8'h9A

/*------------------- 通用寄存器堆参数 -------------------*/
`define REG_BUS         31: 0               // 寄存器数据宽度
`define REG_ADDR_BUS    4 : 0               // 寄存器地址宽度
`define REG_NUM         32                  // 32个通用寄存器
`define REG_NOP         5'b00000            // 零号寄存器 $zero

/*------------------- 动态分支预测参数 -------------------*/
`define BP_IDX_BITS     6                   // 64项 BHT + BTB
`define BP_ENTRIES      64
