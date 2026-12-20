#include "trap.h"
# Stage 1 Test 3: Word & Byte Memory Access (lw, sw, lb sign-ext, sb 4 byte lanes)
    .set noreorder
    .set noat
    .globl main
    .data
init_words:
    .word 0x11223344, 0xaabbccdd, 0x00000884, 0xfeed0884
    .text
main:
    lui   $s0, 0x8001
    lw    $t0, 0($s0)            # 0x11223344
    lw    $t1, 4($s0)            # 0xaabbccdd
    lw    $t2, 8($s0)            # 0x00000884
    lw    $t3, 12($s0)           # 0xfeed0884

    # Test lb sign-extension on all 4 byte lanes of 0xaabbccdd (little-endian: dd, cc, bb, aa)
    lb    $t4, 4($s0)            # 0xffffffdd
    lb    $t5, 5($s0)            # 0xffffffcc
    lb    $t6, 6($s0)            # 0xffffffbb
    lb    $t7, 7($s0)            # 0xffffffaa

    # Test lb positive bytes on 0x11223344 (44, 33, 22, 11)
    lb    $a0, 0($s0)            # 0x00000044
    lb    $a1, 1($s0)            # 0x00000033
    lb    $a2, 2($s0)            # 0x00000022
    lb    $a3, 3($s0)            # 0x00000011

    # Test sw then lw
    sw    $t0, 0x20($s0)
    sw    $t1, 0x24($s0)
    lw    $s1, 0x20($s0)         # 0x11223344
    lw    $s2, 0x24($s0)         # 0xaabbccdd

    # Test sb into all 4 byte lanes (read-modify-write on 32-bit data_ram)
    ori   $s3, $zero, 0x12
    ori   $s4, $zero, 0x94
    ori   $s5, $zero, 0x56
    ori   $s6, $zero, 0xf8
    sb    $s3, 0x30($s0)         # lane 0 = 0x12
    sb    $s4, 0x31($s0)         # lane 1 = 0x94
    sb    $s5, 0x32($s0)         # lane 2 = 0x56
    sb    $s6, 0x33($s0)         # lane 3 = 0xf8
    lw    $s7, 0x30($s0)         # must be 0xf8569412!

    # Overwrite single middle byte without clobbering neighbors
    ori   $v0, $zero, 0x7a
    sb    $v0, 0x31($s0)
    lw    $v1, 0x30($s0)         # must be 0xf8567a12!
    lb    $t8, 0x31($s0)         # 0x0000007a
    lb    $t9, 0x33($s0)         # 0xfffffff8
    HIT_GOOD_TRAP
halt:
    b     halt
    nop
