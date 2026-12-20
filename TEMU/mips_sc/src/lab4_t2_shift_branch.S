#include "trap.h"
# Stage 1 Test 2: Shift & Branch instructions (sll, srlv, beq, bne, bltz)
    .set noreorder
    .set noat
    .globl main
    .text
main:
    lui   $t0, 0xcfe5
    ori   $t0, $t0, 0x4c57       # t0 = 0xcfe54c57
    ori   $t1, $zero, 6
    srlv  $t2, $t0, $t1          # t2 = 0x033f9531 (Group 10: srlv)
    ori   $t1, $zero, 0x26       # shift amount uses lower 5 bits only (6)
    srlv  $t3, $t0, $t1          # t3 = 0x033f9531
    sll   $t4, $t2, 4            # t4 = 0x33f95310
    sll   $t5, $t0, 0            # t5 = 0xcfe54c57
    ori   $t1, $zero, 31
    srlv  $t6, $t0, $t1          # t6 = 0x00000001
    sll   $t7, $t6, 31           # t7 = 0x80000000 (negative!)

    # Test beq / bne
    ori   $s0, $zero, 0
    beq   $t2, $t3, eq_ok
    ori   $s0, $s0, 0x100        # must be skipped
eq_ok:
    ori   $s0, $s0, 0x001
    bne   $t2, $t3, ne_bad
    ori   $s0, $s0, 0x002        # must execute
    bne   $t2, $t4, ne_ok
ne_bad:
    ori   $s0, $s0, 0x200        # must be skipped
ne_ok:
    ori   $s0, $s0, 0x004

    # Test bltz (negative -> taken, zero -> not taken, positive -> not taken)
    bltz  $t7, bltz_neg_ok       # 0x80000000 < 0 -> taken
    ori   $s0, $s0, 0x400        # must be skipped
bltz_neg_ok:
    ori   $s0, $s0, 0x008
    bltz  $zero, bltz_bad        # 0 < 0 -> false
    ori   $s0, $s0, 0x010
    bltz  $t2, bltz_bad          # 0x033f9531 < 0 -> false
    ori   $s0, $s0, 0x020
    b     bltz_done
bltz_bad:
    ori   $s0, $s0, 0x800
bltz_done:
    # Backward loop using bltz (counts -4, -3, -2, -1 -> exits at 0)
    addiu $s1, $zero, -4
    ori   $s2, $zero, 0
neg_loop:
    addiu $s2, $s2, 10
    addiu $s1, $s1, 1
    bltz  $s1, neg_loop
    addu  $v0, $s0, $s2          # s0=0x3f, s2=40(0x28) -> v0=0x67
    HIT_GOOD_TRAP
halt:
    b     halt
    nop
