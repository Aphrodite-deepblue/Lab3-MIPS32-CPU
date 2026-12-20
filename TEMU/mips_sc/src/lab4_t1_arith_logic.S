#include "trap.h"
# Stage 1 Test 1: Arithmetic & Logic instructions (lui, ori, andi, and, or, xor, addu, addiu, sub)
    .set noreorder
    .set noat
    .globl main
    .text
main:
    lui   $t0, 0x1234
    ori   $t0, $t0, 0x5678       # t0 = 0x12345678
    lui   $t1, 0x8765
    ori   $t1, $t1, 0x4321       # t1 = 0x87654321
    addu  $t2, $t0, $t1          # t2 = 0x99999999
    sub   $t3, $t0, $t1          # t3 = 0x8acf1357 (Group 10: sub)
    sub   $t4, $t1, $t0          # t4 = 0x7530eca9
    sub   $t5, $t0, $t0          # t5 = 0x00000000
    addiu $t6, $zero, -1         # t6 = 0xffffffff (sign-extend)
    addiu $t7, $t6, 1            # t7 = 0x00000000 (wrap-around)
    addiu $s0, $t0, -0x1234      # s0 = 0x12344444
    addiu $s1, $t0, 0x7fff       # s1 = 0x1234d677
    and   $s2, $t0, $t1          # s2 = 0x02244220
    andi  $s3, $t0, 0xf0f0       # s3 = 0x00005070 (zero-extend!)
    andi  $s4, $t6, 0x8001       # s4 = 0x00008001 (must NOT sign-extend!)
    or    $s5, $t0, $t1          # s5 = 0x97755779
    ori   $s6, $t6, 0x8000       # s6 = 0xffffffff
    xor   $s7, $t0, $t1          # s7 = 0x95511559
    xor   $a0, $s7, $t1          # a0 = 0x12345678 == t0
    sub   $a1, $zero, $t0        # a1 = 0xedcba988
    addu  $a2, $t0, $a1          # a2 = 0x00000000
    addu  $zero, $t0, $t1        # $zero write-protection test
    ori   $zero, $zero, 0xffff   # $zero write-protection test
    addu  $v0, $zero, $s7        # v0 = 0x95511559
    sub   $v1, $s5, $s2          # v1 = 0x95511559 == xor!
    xor   $a3, $v0, $v1          # a3 = 0x00000000
    HIT_GOOD_TRAP
halt:
    b     halt
    nop
