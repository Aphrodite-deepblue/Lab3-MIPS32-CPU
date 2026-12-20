# Self-Selected Comprehensive SoC Test Program (Group 10, Level 1 MIPS32)
# Exercises ALL 17 Group-10 instructions + UART + LED + 9-digit 7-Seg + SW_1/SW_2 + BTN + BP Perf Counters.
#
# MMIO Map (Base $s0 = 0xBFD00000):
#   0x03F8 : UART Data (R: RX byte, W: TX byte)
#   0x03FC : UART Status (bit0: TX idle, bit1: RX ready)
#   0x0400 : LED[31:0] (R/W)
#   0x0404 : SEG_LO[31:0] (7-seg digits 0..7, R/W)
#   0x0408 : SEG_HI[3:0]  (7-seg digit 8, R/W)
#   0x0410 : SW_1[31:0]   (R)
#   0x0414 : SW_2[31:0]   (R)
#   0x0418 : BTN[7:0]     (R)
#   0x0420 : PERF_CYCLES  (R)
#   0x0424 : PERF_BR_TOT  (R)
#   0x0428 : PERF_BR_HIT  (R)
#   0x042C : PERF_BR_MISS (R)

    .set noreorder
    .set noat
    .globl __start

    .data
str_banner:
    .asciz "MiniMIPS32-G10 Ready!\r\n[1]Calc [2]Sort [3]IO [4]BP\r\n"
    .p2align 2
str_m1_sum:
    .asciz "M1 SUM="
    .p2align 2
str_m1_sub:
    .asciz " SUB="
    .p2align 2
str_m1_srlv:
    .asciz " SRLV="
    .p2align 2
str_m1_xor:
    .asciz " XOR="
    .p2align 2
str_m2_min:
    .asciz "M2 MIN="
    .p2align 2
str_m2_max:
    .asciz " MAX="
    .p2align 2
str_m2_chk:
    .asciz " CHK="
    .p2align 2
str_m3_sw1:
    .asciz "M3 SW1="
    .p2align 2
str_m3_sw2:
    .asciz " SW2="
    .p2align 2
str_m3_btn:
    .asciz " BTN="
    .p2align 2
str_m4_cyc:
    .asciz "M4 CYC="
    .p2align 2
str_m4_br:
    .asciz " BR="
    .p2align 2
str_m4_hit:
    .asciz " HIT="
    .p2align 2
str_m4_miss:
    .asciz " MISS="
    .p2align 2
str_crlf:
    .asciz "\r\n"
    .p2align 2
str_err:
    .asciz "ERR\r\n"
    .p2align 2
sort_src:
    .word 120, -45, 7, -1024, 0, 999, -1, 42
    .word 512, -128, 33, -7, 16, 256, -512, 88

    .text
__start:
    lui   $s0, 0xBFD0             # MMIO base = 0xBFD00000
    ori   $s6, $zero, 0           # prev_btn = 0

    # Boot indicator: LED = 0x00000001, 7-seg = A 2026 0010 (ID 2026, Group 10)
    ori   $t0, $zero, 0x0001
    sw    $t0, 0x0400($s0)
    lui   $t0, 0x2026
    ori   $t0, $t0, 0x0010
    sw    $t0, 0x0404($s0)
    ori   $t0, $zero, 0x000A
    sw    $t0, 0x0408($s0)

    # Print boot banner
    la    $a0, str_banner
    ori   $s7, $zero, 0
    b     uart_puts
    nop

# -------------------- Main Interactive Poll Loop --------------------
main_loop:
    # 1) Check UART RX ready (bit 1 of 0xBFD003FC)
    lb    $t0, 0x03FC($s0)
    andi  $t0, $t0, 0x0002
    beqz  $t0, poll_buttons
    nop
    lb    $a3, 0x03F8($s0)        # command char in $a3

    ori   $t1, $zero, 0x31        # '1'
    beq   $a3, $t1, cmd_calc
    nop
    ori   $t1, $zero, 0x32        # '2'
    beq   $a3, $t1, cmd_sort
    nop
    ori   $t1, $zero, 0x33        # '3'
    beq   $a3, $t1, cmd_io
    nop
    ori   $t1, $zero, 0x34        # '4'
    beq   $a3, $t1, cmd_bp
    nop
    b     cmd_err
    nop

poll_buttons:
    # 2) Check rising edge of BTN[3:0]
    lw    $t0, 0x0418($s0)
    andi  $t0, $t0, 0x00FF
    xor   $t1, $t0, $s6           # changed bits
    and   $t1, $t1, $t0           # rising edges = (~prev) & curr
    ori   $s6, $t0, 0             # prev_btn = curr
    beqz  $t1, main_loop
    nop
    andi  $t2, $t1, 0x0001
    bnez  $t2, cmd_calc
    nop
    andi  $t2, $t1, 0x0002
    bnez  $t2, cmd_sort
    nop
    andi  $t2, $t1, 0x0004
    bnez  $t2, cmd_io
    nop
    andi  $t2, $t1, 0x0008
    bnez  $t2, cmd_bp
    nop
    b     main_loop
    nop

# -------------------- Mode 1: Switch ALU Calculator --------------------
cmd_calc:
    lw    $s1, 0x0410($s0)        # SW_1
    lw    $s2, 0x0414($s0)        # SW_2
    andi  $t0, $s1, 0xFFFF        # A = SW_1[15:0]
    andi  $t1, $s2, 0xFFFF        # B = SW_2[15:0]

    addu  $s3, $t0, $t1           # SUM = A + B
    sub   $s4, $t0, $t1           # DIFF = A - B (sub)
    srlv  $s5, $t0, $t1           # SH = A >> B[4:0] (srlv)
    xor   $t8, $t0, $t1           # XR = A ^ B

    # Update LED & 7-seg: SEG_LO = {DIFF[15:0], SUM[15:0]}, SEG_HI = 1
    sll   $t2, $s4, 16
    andi  $t3, $s3, 0xFFFF
    or    $t2, $t2, $t3
    sw    $t2, 0x0400($s0)        # LED
    sw    $t2, 0x0404($s0)        # SEG_LO
    ori   $t2, $zero, 1
    sw    $t2, 0x0408($s0)        # SEG_HI

    la    $a0, str_m1_sum
    ori   $s7, $zero, 1
    b     uart_puts
    nop
ret_m1_1:
    ori   $a1, $s3, 0
    ori   $s7, $zero, 2
    b     uart_puthex
    nop
ret_m1_2:
    la    $a0, str_m1_sub
    ori   $s7, $zero, 3
    b     uart_puts
    nop
ret_m1_3:
    ori   $a1, $s4, 0
    ori   $s7, $zero, 4
    b     uart_puthex
    nop
ret_m1_4:
    la    $a0, str_m1_srlv
    ori   $s7, $zero, 5
    b     uart_puts
    nop
ret_m1_5:
    ori   $a1, $s5, 0
    ori   $s7, $zero, 6
    b     uart_puthex
    nop
ret_m1_6:
    la    $a0, str_m1_xor
    ori   $s7, $zero, 7
    b     uart_puts
    nop
ret_m1_7:
    ori   $a1, $t8, 0
    ori   $s7, $zero, 8
    b     uart_puthex
    nop
ret_m1_8:
    la    $a0, str_crlf
    ori   $s7, $zero, 0
    b     uart_puts
    nop

# -------------------- Mode 2: 16-Word Signed Bubble Sort --------------------
cmd_sort:
    la    $t0, sort_src           # source array in .data
    lui   $t1, 0x8001
    ori   $t1, $t1, 0x0200        # work buffer = 0x80010200
    ori   $t2, $zero, 16          # N = 16
copy_loop:
    lw    $t3, 0($t0)
    sw    $t3, 0($t1)
    addiu $t0, $t0, 4
    addiu $t1, $t1, 4
    addiu $t2, $t2, -1
    bnez  $t2, copy_loop
    nop

    lui   $s1, 0x8001
    ori   $s1, $s1, 0x0200        # base = 0x80010200
    ori   $t0, $zero, 15          # outer = N - 1
s2_outer:
    beqz  $t0, s2_done
    nop
    ori   $t1, $zero, 0           # j = 0
s2_inner:
    beq   $t1, $t0, s2_next
    nop
    sll   $t2, $t1, 2
    addu  $t3, $s1, $t2
    lw    $t4, 0($t3)             # arr[j]
    lw    $t5, 4($t3)             # arr[j+1]
    sub   $t6, $t5, $t4           # arr[j+1] - arr[j]
    bltz  $t6, s2_swap            # if arr[j+1] < arr[j], swap
    nop
    b     s2_noswap
    nop
s2_swap:
    sw    $t5, 0($t3)
    sw    $t4, 4($t3)
s2_noswap:
    addiu $t1, $t1, 1
    b     s2_inner
    nop
s2_next:
    addiu $t0, $t0, -1
    b     s2_outer
    nop

s2_done:
    # Compute checksum over 16 sorted words
    ori   $s5, $zero, 0           # chk = 0
    ori   $t1, $zero, 0
    ori   $t7, $zero, 16
s2_chk:
    sll   $t2, $t1, 2
    addu  $t3, $s1, $t2
    lw    $t4, 0($t3)
    andi  $t5, $t1, 7
    srlv  $t6, $t4, $t5
    xor   $s5, $s5, $t6
    addu  $s5, $s5, $t4
    addiu $t1, $t1, 1
    bne   $t1, $t7, s2_chk
    nop

    lw    $s3, 0($s1)             # MIN = arr[0] = -1024 (0xFFFFFC00)
    lw    $s4, 60($s1)            # MAX = arr[15] = 999  (0x000003E7)

    # Display: LED = CHK, SEG_LO = {MAX[15:0], MIN[15:0]}, SEG_HI = 2
    sw    $s5, 0x0400($s0)
    sll   $t2, $s4, 16
    andi  $t3, $s3, 0xFFFF
    or    $t2, $t2, $t3
    sw    $t2, 0x0404($s0)
    ori   $t2, $zero, 2
    sw    $t2, 0x0408($s0)

    la    $a0, str_m2_min
    ori   $s7, $zero, 9
    b     uart_puts
    nop
ret_m2_1:
    ori   $a1, $s3, 0
    ori   $s7, $zero, 10
    b     uart_puthex
    nop
ret_m2_2:
    la    $a0, str_m2_max
    ori   $s7, $zero, 11
    b     uart_puts
    nop
ret_m2_3:
    ori   $a1, $s4, 0
    ori   $s7, $zero, 12
    b     uart_puthex
    nop
ret_m2_4:
    la    $a0, str_m2_chk
    ori   $s7, $zero, 13
    b     uart_puts
    nop
ret_m2_5:
    ori   $a1, $s5, 0
    ori   $s7, $zero, 14
    b     uart_puthex
    nop
ret_m2_6:
    la    $a0, str_crlf
    ori   $s7, $zero, 0
    b     uart_puts
    nop

# -------------------- Mode 3: Hardware I/O Monitor --------------------
cmd_io:
    lw    $s3, 0x0410($s0)        # SW_1
    lw    $s4, 0x0414($s0)        # SW_2
    lw    $s5, 0x0418($s0)        # BTN
    sw    $s3, 0x0400($s0)        # LED = SW_1
    sw    $s4, 0x0404($s0)        # SEG_LO = SW_2
    andi  $t0, $s5, 0x000F
    sw    $t0, 0x0408($s0)        # SEG_HI = BTN[3:0]

    la    $a0, str_m3_sw1
    ori   $s7, $zero, 15
    b     uart_puts
    nop
ret_m3_1:
    ori   $a1, $s3, 0
    ori   $s7, $zero, 16
    b     uart_puthex
    nop
ret_m3_2:
    la    $a0, str_m3_sw2
    ori   $s7, $zero, 17
    b     uart_puts
    nop
ret_m3_3:
    ori   $a1, $s4, 0
    ori   $s7, $zero, 18
    b     uart_puthex
    nop
ret_m3_4:
    la    $a0, str_m3_btn
    ori   $s7, $zero, 19
    b     uart_puts
    nop
ret_m3_5:
    ori   $a1, $s5, 0
    ori   $s7, $zero, 20
    b     uart_puthex
    nop
ret_m3_6:
    la    $a0, str_crlf
    ori   $s7, $zero, 0
    b     uart_puts
    nop

# -------------------- Mode 4: Branch Predictor Performance Counters --------------------
cmd_bp:
    lw    $s3, 0x0420($s0)        # PERF_CYCLES
    lw    $s4, 0x0424($s0)        # PERF_BR_TOT
    lw    $s5, 0x0428($s0)        # PERF_BR_HIT
    lw    $t8, 0x042C($s0)        # PERF_BR_MISS

    # Display: LED = HIT, SEG_LO = {BR[15:0], HIT[15:0]}, SEG_HI = 4
    sw    $s5, 0x0400($s0)
    sll   $t2, $s4, 16
    andi  $t3, $s5, 0xFFFF
    or    $t2, $t2, $t3
    sw    $t2, 0x0404($s0)
    ori   $t2, $zero, 4
    sw    $t2, 0x0408($s0)

    la    $a0, str_m4_cyc
    ori   $s7, $zero, 21
    b     uart_puts
    nop
ret_m4_1:
    ori   $a1, $s3, 0
    ori   $s7, $zero, 22
    b     uart_puthex
    nop
ret_m4_2:
    la    $a0, str_m4_br
    ori   $s7, $zero, 23
    b     uart_puts
    nop
ret_m4_3:
    ori   $a1, $s4, 0
    ori   $s7, $zero, 24
    b     uart_puthex
    nop
ret_m4_4:
    la    $a0, str_m4_hit
    ori   $s7, $zero, 25
    b     uart_puts
    nop
ret_m4_5:
    ori   $a1, $s5, 0
    ori   $s7, $zero, 26
    b     uart_puthex
    nop
ret_m4_6:
    la    $a0, str_m4_miss
    ori   $s7, $zero, 27
    b     uart_puts
    nop
ret_m4_7:
    ori   $a1, $t8, 0
    ori   $s7, $zero, 28
    b     uart_puthex
    nop
ret_m4_8:
    la    $a0, str_crlf
    ori   $s7, $zero, 0
    b     uart_puts
    nop

# -------------------- Unknown Command Error --------------------
cmd_err:
    addiu $t0, $zero, -1
    sw    $t0, 0x0400($s0)        # LED = 0xFFFFFFFF
    ori   $t0, $zero, 0x000E
    sw    $t0, 0x0408($s0)        # SEG_HI = E
    la    $a0, str_err
    ori   $s7, $zero, 0
    b     uart_puts
    nop

# ==================== Helper: uart_puts ($a0 = NUL-terminated string in .data) ====================
uart_puts:
    lb    $t0, 0($a0)
    beqz  $t0, ret_dispatch
    nop
puts_wait:
    lb    $t1, 0x03FC($s0)
    andi  $t1, $t1, 0x0001
    beqz  $t1, puts_wait
    nop
    sb    $t0, 0x03F8($s0)
    addiu $a0, $a0, 1
    b     uart_puts
    nop

# ==================== Helper: uart_puthex ($a1 = 32-bit value) ====================
uart_puthex:
    ori   $t2, $zero, 28          # shift = 28, 24, ..., 0
hex_loop:
    srlv  $t0, $a1, $t2
    andi  $t0, $t0, 0x000F
    addiu $t3, $t0, -10
    bltz  $t3, hex_digit
    nop
    addiu $t0, $t0, 55            # 'A' - 10 = 55
    b     hex_wait
    nop
hex_digit:
    addiu $t0, $t0, 48            # '0' = 48
hex_wait:
    lb    $t1, 0x03FC($s0)
    andi  $t1, $t1, 0x0001
    beqz  $t1, hex_wait
    nop
    sb    $t0, 0x03F8($s0)
    addiu $t2, $t2, -4
    bltz  $t2, ret_dispatch
    nop
    b     hex_loop
    nop

# ==================== Return Site Dispatcher (using $s7, no jal/jr needed) ====================
ret_dispatch:
    beqz  $s7, main_loop
    nop
    ori   $t9, $zero, 1
    beq   $s7, $t9, ret_m1_1
    nop
    ori   $t9, $zero, 2
    beq   $s7, $t9, ret_m1_2
    nop
    ori   $t9, $zero, 3
    beq   $s7, $t9, ret_m1_3
    nop
    ori   $t9, $zero, 4
    beq   $s7, $t9, ret_m1_4
    nop
    ori   $t9, $zero, 5
    beq   $s7, $t9, ret_m1_5
    nop
    ori   $t9, $zero, 6
    beq   $s7, $t9, ret_m1_6
    nop
    ori   $t9, $zero, 7
    beq   $s7, $t9, ret_m1_7
    nop
    ori   $t9, $zero, 8
    beq   $s7, $t9, ret_m1_8
    nop
    ori   $t9, $zero, 9
    beq   $s7, $t9, ret_m2_1
    nop
    ori   $t9, $zero, 10
    beq   $s7, $t9, ret_m2_2
    nop
    ori   $t9, $zero, 11
    beq   $s7, $t9, ret_m2_3
    nop
    ori   $t9, $zero, 12
    beq   $s7, $t9, ret_m2_4
    nop
    ori   $t9, $zero, 13
    beq   $s7, $t9, ret_m2_5
    nop
    ori   $t9, $zero, 14
    beq   $s7, $t9, ret_m2_6
    nop
    ori   $t9, $zero, 15
    beq   $s7, $t9, ret_m3_1
    nop
    ori   $t9, $zero, 16
    beq   $s7, $t9, ret_m3_2
    nop
    ori   $t9, $zero, 17
    beq   $s7, $t9, ret_m3_3
    nop
    ori   $t9, $zero, 18
    beq   $s7, $t9, ret_m3_4
    nop
    ori   $t9, $zero, 19
    beq   $s7, $t9, ret_m3_5
    nop
    ori   $t9, $zero, 20
    beq   $s7, $t9, ret_m3_6
    nop
    ori   $t9, $zero, 21
    beq   $s7, $t9, ret_m4_1
    nop
    ori   $t9, $zero, 22
    beq   $s7, $t9, ret_m4_2
    nop
    ori   $t9, $zero, 23
    beq   $s7, $t9, ret_m4_3
    nop
    ori   $t9, $zero, 24
    beq   $s7, $t9, ret_m4_4
    nop
    ori   $t9, $zero, 25
    beq   $s7, $t9, ret_m4_5
    nop
    ori   $t9, $zero, 26
    beq   $s7, $t9, ret_m4_6
    nop
    ori   $t9, $zero, 27
    beq   $s7, $t9, ret_m4_7
    nop
    ori   $t9, $zero, 28
    beq   $s7, $t9, ret_m4_8
    nop
    b     main_loop
    nop
