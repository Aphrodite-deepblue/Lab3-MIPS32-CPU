#include "trap.h"
# Stage 1 Test 6: Comprehensive 17-instruction test (Signed Bubble Sort + Fibonacci + Checksum)
    .set noreorder
    .set noat
    .globl main
    .data
arr_data:
    .word 15, -3, 42, -100, 0, 7, 15, -1
    .text
main:
    lui   $s0, 0x8001            # base = 0x80010000
    ori   $s1, $zero, 8          # N = 8

    # Part 1: Signed Bubble Sort on 8 words using sub + bltz
    addiu $t0, $s1, -1           # outer = N - 1
sort_outer:
    beq   $t0, $zero, sort_done
    ori   $t1, $zero, 0          # j = 0
sort_inner:
    beq   $t1, $t0, sort_next_outer
    sll   $t2, $t1, 2            # byte offset = j * 4
    addu  $t3, $s0, $t2          # &arr[j]
    lw    $t4, 0($t3)            # a = arr[j]
    lw    $t5, 4($t3)            # b = arr[j+1]
    sub   $t6, $t5, $t4          # diff = b - a
    bltz  $t6, do_swap           # if b < a, swap
    b     no_swap
do_swap:
    sw    $t5, 0($t3)
    sw    $t4, 4($t3)
no_swap:
    addiu $t1, $t1, 1
    b     sort_inner
sort_next_outer:
    addiu $t0, $t0, -1
    b     sort_outer
sort_done:

    # Part 2: Compute checksum over sorted array + byte/shift ops
    ori   $s2, $zero, 0          # checksum
    ori   $t1, $zero, 0
chk_loop:
    sll   $t2, $t1, 2
    addu  $t3, $s0, $t2
    lw    $t4, 0($t3)
    andi  $t5, $t1, 3
    srlv  $t6, $t4, $t5          # Group 10: srlv
    xor   $s2, $s2, $t6
    addu  $s2, $s2, $t4
    addiu $t1, $t1, 1
    bne   $t1, $s1, chk_loop

    # Part 3: Store checksum bytes individually and read back
    sb    $s2, 0x40($s0)
    ori   $t7, $zero, 8
    srlv  $t8, $s2, $t7
    sb    $t8, 0x41($s0)
    ori   $t7, $zero, 16
    srlv  $t8, $s2, $t7
    sb    $t8, 0x42($s0)
    ori   $t7, $zero, 24
    srlv  $t8, $s2, $t7
    sb    $t8, 0x43($s0)
    lw    $s3, 0x40($s0)         # must equal $s2
    sub   $v0, $s3, $s2          # must be 0
    lw    $v1, 0($s0)            # min element = -100 (0xffffff9c)
    lw    $a0, 28($s0)           # max element = 42 (0x0000002a)
    HIT_GOOD_TRAP
halt:
    b     halt
    nop
