`include "defines.v"

module MiniMIPS32_Lite_FullSyS(
    input  wire        clk,       // 50MHz
    input  wire        locked,

    input  wire        rxd,       // 串口接收端
    output logic       txd,       // 串口发送端

    input  wire [31:0] sw_1,      // 第一组拨码开关
    input  wire [31:0] sw_2,      // 第二组拨码开关
    output logic [31:0] led,      // 32位 LED 灯
    output logic [3:0]  seg_cs,   // 7段数码管位选信号
    output logic [7:0]  seg_data, // 7段数码管段选数据
    input  wire [7:0]  btn        // 8位按键输入
);

    /*-------------------- 复位同步（低有效） --------------------*/
    logic rst_n;
    always_ff @(posedge clk or negedge locked) begin
        if (~locked) rst_n <= 1'b0;
        else         rst_n <= 1'b1;
    end

    /*-------------------- 外设输入两级同步防亚稳态 --------------------*/
    logic [31:0] sw_1_s1, sw_1_s2;
    logic [31:0] sw_2_s1, sw_2_s2;
    logic [ 7:0] btn_s1,  btn_s2;

    always_ff @(posedge clk or negedge rst_n) begin
        if (~rst_n) begin
            sw_1_s1 <= 32'h0; sw_1_s2 <= 32'h0;
            sw_2_s1 <= 32'h0; sw_2_s2 <= 32'h0;
            btn_s1  <=  8'h0; btn_s2  <=  8'h0;
        end else begin
            sw_1_s1 <= sw_1;  sw_1_s2 <= sw_1_s1;
            sw_2_s1 <= sw_2;  sw_2_s2 <= sw_2_s1;
            btn_s1  <= btn;   btn_s2  <= btn_s1;
        end
    end

    /*-------------------- CPU 核心互联信号 --------------------*/
    logic [31:0] iaddr;
    logic [31:0] inst;
    logic        dce;
    logic        dwe;
    logic        dbyte;
    logic [31:0] daddr;
    logic [31:0] din;
    logic [31:0] dout;

    logic [31:0] perf_cycles;
    logic [31:0] perf_branch_total;
    logic [31:0] perf_branch_hit;
    logic [31:0] perf_branch_miss;

    /*-------------------- 第一级总线地址译码（纯组合逻辑，精简译码级数以优化50MHz时序） --------------------*/
    // 0x8000_0000 ~ 0x8000_FFFF : inst_rom（64KB，MEM 访存优先于 IF 取指）
    // 0x8001_0000 ~ 0x8001_FFFF : data_ram（64KB）
    // 0xBFD0_xxxx               : MMIO 外设空间
    wire sel_irom = dce && (~dwe) && (daddr[31:28] == 4'h8) && (~daddr[16]);
    wire sel_dram = dce && (daddr[31:28] == 4'h8) && daddr[16];
    wire sel_mmio = dce && (daddr[31:28] == 4'hB);

    // inst_rom 访问端口仲裁：MEM 优先，发生冲突时暂停 IF 1 拍
    wire [13:0] irom_addr = sel_irom ? daddr[15:2] : iaddr[15:2];
    logic [31:0] irom_spo;
    assign inst = irom_spo;

    // data_ram 字节序适配与 sb 单周期读-改-写
    logic [31:0] dram_spo;
    wire  [31:0] dram_word_le = {dram_spo[7:0], dram_spo[15:8], dram_spo[23:16], dram_spo[31:24]};

    logic [31:0] dram_sb_word_le;
    always_comb begin
        dram_sb_word_le = dram_word_le;
        case (daddr[1:0])
            2'b00: dram_sb_word_le[7:0]   = din[7:0];
            2'b01: dram_sb_word_le[15:8]  = din[7:0];
            2'b10: dram_sb_word_le[23:16] = din[7:0];
            2'b11: dram_sb_word_le[31:24] = din[7:0];
        endcase
    end

    wire [31:0] dram_w_le = dbyte ? dram_sb_word_le : din;
    wire [31:0] dram_din  = {dram_w_le[7:0], dram_w_le[15:8], dram_w_le[23:16], dram_w_le[31:24]};
    wire        dram_we   = sel_dram && dwe;

    /*-------------------- 第二级外设 I/O 译码与控制器 --------------------*/
    // UART 固定地址：0xBFD0_03F8 (Data), 0xBFD0_03FC (Status)
    wire sel_uart_data   = sel_mmio && (daddr[15:0] == 16'h03F8);
    wire sel_uart_status = sel_mmio && (daddr[15:0] == 16'h03FC);
    wire uart_data_re    = sel_uart_data && (~dwe);
    wire uart_data_we    = sel_uart_data && dwe;

    // 自定义外设与分支预测性能计数器地址（0xBFD0_04xx）
    wire sel_led         = sel_mmio && (daddr[15:2] == 14'h0100); // 0xBFD0_0400
    wire sel_seg_lo      = sel_mmio && (daddr[15:2] == 14'h0101); // 0xBFD0_0404
    wire sel_seg_hi      = sel_mmio && (daddr[15:2] == 14'h0102); // 0xBFD0_0408
    wire sel_sw1         = sel_mmio && (daddr[15:2] == 14'h0104); // 0xBFD0_0410
    wire sel_sw2         = sel_mmio && (daddr[15:2] == 14'h0105); // 0xBFD0_0414
    wire sel_btn         = sel_mmio && (daddr[15:2] == 14'h0106); // 0xBFD0_0418
    wire sel_perf_cyc    = sel_mmio && (daddr[15:2] == 14'h0108); // 0xBFD0_0420
    wire sel_perf_br     = sel_mmio && (daddr[15:2] == 14'h0109); // 0xBFD0_0424
    wire sel_perf_hit    = sel_mmio && (daddr[15:2] == 14'h010A); // 0xBFD0_0428
    wire sel_perf_miss   = sel_mmio && (daddr[15:2] == 14'h010B); // 0xBFD0_042C

    // UART 收发模块（50MHz, 9600bps, 8N1/8N2）
    logic [7:0] ext_uart_rx;
    logic       ext_uart_ready;
    logic       ext_uart_clear;
    logic       ext_uart_busy;

    logic [7:0] uart_rx_buf;
    logic       uart_rx_avai;
    logic [7:0] uart_tx_data;
    logic       uart_tx_start;

    async_receiver #(.ClkFrequency(50000000), .Baud(9600)) ext_uart_r (
        .clk            (clk),
        .RxD            (rxd),
        .RxD_data_ready (ext_uart_ready),
        .RxD_clear      (ext_uart_clear),
        .RxD_data       (ext_uart_rx)
    );
    assign ext_uart_clear = ext_uart_ready;

    always_ff @(posedge clk or negedge rst_n) begin
        if (~rst_n) begin
            uart_rx_buf  <= 8'h00;
            uart_rx_avai <= 1'b0;
        end else if (ext_uart_ready) begin
            uart_rx_buf  <= ext_uart_rx;
            uart_rx_avai <= 1'b1;
        end else if (uart_data_re) begin
            uart_rx_avai <= 1'b0;
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (~rst_n) begin
            uart_tx_data  <= 8'h00;
            uart_tx_start <= 1'b0;
        end else if (uart_data_we && (~ext_uart_busy) && (~uart_tx_start)) begin
            uart_tx_data  <= din[7:0];
            uart_tx_start <= 1'b1;
        end else begin
            uart_tx_start <= 1'b0;
        end
    end

    async_transmitter #(.ClkFrequency(50000000), .Baud(9600)) ext_uart_t (
        .clk       (clk),
        .TxD       (txd),
        .TxD_busy  (ext_uart_busy),
        .TxD_start (uart_tx_start),
        .TxD_data  (uart_tx_data)
    );

    wire        uart_tx_idle = (~ext_uart_busy) && (~uart_tx_start);
    wire [31:0] uart_status  = {30'b0, uart_rx_avai, uart_tx_idle};

    // LED 与 9 位 7 段数码管 MMIO 寄存器
    logic [31:0] led_reg;
    logic [31:0] seg_lo_reg;
    logic [ 3:0] seg_hi_reg;

    always_ff @(posedge clk or negedge rst_n) begin
        if (~rst_n) begin
            led_reg    <= 32'h0000_0000;
            seg_lo_reg <= 32'h0000_0000;
            seg_hi_reg <=  4'h0;
        end else begin
            if (sel_led && dwe) begin
                if (dbyte) begin
                    case (daddr[1:0])
                        2'b00: led_reg[7:0]   <= din[7:0];
                        2'b01: led_reg[15:8]  <= din[7:0];
                        2'b10: led_reg[23:16] <= din[7:0];
                        2'b11: led_reg[31:24] <= din[7:0];
                    endcase
                end else begin
                    led_reg <= din;
                end
            end

            if (sel_seg_lo && dwe) begin
                if (dbyte) begin
                    case (daddr[1:0])
                        2'b00: seg_lo_reg[7:0]   <= din[7:0];
                        2'b01: seg_lo_reg[15:8]  <= din[7:0];
                        2'b10: seg_lo_reg[23:16] <= din[7:0];
                        2'b11: seg_lo_reg[31:24] <= din[7:0];
                    endcase
                end else begin
                    seg_lo_reg <= din;
                end
            end

            if (sel_seg_hi && dwe) begin
                seg_hi_reg <= din[3:0];
            end
        end
    end

    assign led = led_reg;

    // 7 段数码管扫描驱动
    logic [3:0] seg_wdata[0:8];
    assign seg_wdata[0] = seg_lo_reg[ 3: 0];
    assign seg_wdata[1] = seg_lo_reg[ 7: 4];
    assign seg_wdata[2] = seg_lo_reg[11: 8];
    assign seg_wdata[3] = seg_lo_reg[15:12];
    assign seg_wdata[4] = seg_lo_reg[19:16];
    assign seg_wdata[5] = seg_lo_reg[23:20];
    assign seg_wdata[6] = seg_lo_reg[27:24];
    assign seg_wdata[7] = seg_lo_reg[31:28];
    assign seg_wdata[8] = seg_hi_reg[ 3: 0];

    x7seg seg_cs_data_gen0 (
        .clk       (clk),
        .seg_wdata (seg_wdata),
        .seg_cs    (seg_cs),
        .seg_data  (seg_data)
    );

    /*-------------------- 总线读数据多路汇聚 --------------------*/
    logic [31:0] mmio_dout;
    always_comb begin
        if      (sel_uart_data)   mmio_dout = {24'b0, uart_rx_buf};
        else if (sel_uart_status) mmio_dout = uart_status;
        else if (sel_led)         mmio_dout = led_reg;
        else if (sel_seg_lo)      mmio_dout = seg_lo_reg;
        else if (sel_seg_hi)      mmio_dout = {28'b0, seg_hi_reg};
        else if (sel_sw1)         mmio_dout = sw_1_s2;
        else if (sel_sw2)         mmio_dout = sw_2_s2;
        else if (sel_btn)         mmio_dout = {24'b0, btn_s2};
        else if (sel_perf_cyc)    mmio_dout = perf_cycles;
        else if (sel_perf_br)     mmio_dout = perf_branch_total;
        else if (sel_perf_hit)    mmio_dout = perf_branch_hit;
        else if (sel_perf_miss)   mmio_dout = perf_branch_miss;
        else                      mmio_dout = 32'h0000_0000;
    end

    wire [31:0] irom_word_swapped = {irom_spo[7:0], irom_spo[15:8], irom_spo[23:16], irom_spo[31:24]};
    assign dout = sel_irom ? (dbyte ? irom_spo : irom_word_swapped) :
                  sel_dram ? dram_word_le :
                  sel_mmio ? mmio_dout    :
                             32'h0000_0000;

    /*-------------------- 实例化五级流水线 CPU 核 --------------------*/
    MiniMIPS32_Lite MiniMIPS32_Lite0 (
        .cpu_clk_50M       (clk),
        .cpu_rst_n         (rst_n),
        .iaddr             (iaddr),
        .inst              (inst),
        .dce               (dce),
        .dwe               (dwe),
        .dbyte             (dbyte),
        .daddr             (daddr),
        .din               (din),
        .dout              (dout),
        .if_struct_stall   (sel_irom),
        .perf_cycles       (perf_cycles),
        .perf_branch_total (perf_branch_total),
        .perf_branch_hit   (perf_branch_hit),
        .perf_branch_miss  (perf_branch_miss)
    );

    /*-------------------- 实例化指令与数据存储器 IP --------------------*/
    inst_rom inst_rom0 (
        .a   (irom_addr),
        .spo (irom_spo)
    );

    data_ram data_ram0 (
        .a   (daddr[15:2]),
        .d   (dram_din),
        .clk (clk),
        .we  (dram_we),
        .spo (dram_spo)
    );

endmodule
