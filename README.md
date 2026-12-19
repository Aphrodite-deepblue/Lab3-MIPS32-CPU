# 数字设计与计算机体系结构 · 实验三 & 实验四（MiniMIPS32_Lite）

| 项目 | 内容 |
| :--- | :--- |
| 姓名 | 赖弈铭 |
| 学号 | 3022002026 |
| 组号 | 第 10 组 |
| 任务级别 | Level 1（MiniMIPS32_Lite / MIPS32） |
| 目标指令集 | 14 条必做 + 3 条随机（`sub`, `srlv`, `bltz`） |

## 仓库目录结构

```text
.
├── TEMU/          # 实验三：32 位 MIPS 指令集仿真器（支持 Windows / Linux 双平台）
│   ├── temu/      # TEMU C 语言核心源码
│   ├── mips_sc/   # MIPS 汇编测试程序
│   └── tools/     # Windows 辅助汇编与自动化测试脚本
├── CPU/           # 实验四：MiniMIPS32_Lite 处理器内核（Vivado 工程）
├── SoC/           # 实验四：SoC 与功能测试（Vivado 工程）
└── README.md
```

## 实验三：第 10 组支持指令清单（17 条 + 框架保留）

- **14 条必做指令**：`ori`, `lui`, `addu`, `bne`, `lw`, `sw`, `andi`, `or`, `xor`, `addiu`, `beq`, `lb`, `sb`, `sll`
- **3 条随机指令（第 10 组）**：`sub`（算术）、`srlv`（移位）、`bltz`（分支）
- **保留指令**：`and`、`temu_trap`（`0x4a000000`）

## 编译与运行（TEMU）

### Linux
```bash
cd TEMU/mips_sc && make
cd .. && make run
```

### Windows（MinGW）
```powershell
cd TEMU
mingw32-make
python tools/asm_mips.py mips_sc/src/test_all.S .
.\build\temu.exe test_all
```

### 启动图形界面（参考 QtSpim / MARS 布局）
```powershell
python TEMU/tools/temu_gui.py
```

### 一键自动化验证
```powershell
python TEMU/tools/run_tests.py
```
