#include "trap.h"
# Stage 1 Test 5: Dynamic Branch Predictor stress test (nested loops + alternating branches)
    .set noreorder
    .set noat
    .globl main
    .text
main:
    ori   $s0, $zero, 0          # accumulator
    ori   $t0, $zero, 0          # outer i = 0
    ori   $t1, $zero, 6          # outer limit = 6
outer_loop:
    ori   $t2, $zero, 0          # inner j = 0
    ori   $t3, $zero, 8          # inner limit = 8
inner_loop:
    # Alternating branch (j & 1) to exercise BHT 2-bit hysteresis + mispredict recovery
    andi  $t4, $t2, 1
    beq   $t4, $zero, is_even
    addu  $s0, $s0, $t2          # odd: add j
    b     after_parity
is_even:
    addu  $s0, $s0, $t0          # even: add i
    addiu $s0, $s0, 1
after_parity:
    addiu $t2, $t2, 1
    bne   $t2, $t3, inner_loop   # strongly predictable inner loop
    addiu $t0, $t0, 1
    bne   $t0, $t1, outer_loop   # strongly predictable outer loop

    # Verify sum:
    # For each i in 0..5: even j in {0,2,4,6} -> 4*(i+1); odd j in {1,3,5,7} -> 16
    # Total = sum_{i=0..5}(4i + 20) = 4*15 + 120 = 180 (0xb4)
    ori   $s1, $zero, 180
    sub   $v0, $s0, $s1          # must be 0
    HIT_GOOD_TRAP
halt:
    b     halt
    nop
