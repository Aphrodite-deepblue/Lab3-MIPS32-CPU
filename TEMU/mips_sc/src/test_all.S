#include "trap.h"
   .set noat
   .globl main
   .data
   .word 0x12345678
   .word 0x89abcdef

   .text
main:
   # 1. lui / ori / andi / or / xor / and
   lui   $t0, 0x1234           # $t0 = 0x12340000
   ori   $t0, $t0, 0x5678      # $t0 = 0x12345678
   andi  $t1, $t0, 0x0ff0      # $t1 = 0x00000670
   ori   $t2, $zero, 0x00ff    # $t2 = 0x000000ff
   or    $t3, $t1, $t2         # $t3 = 0x000006ff
   xor   $t4, $t3, $t2         # $t4 = 0x00000600
   and   $t5, $t3, $t2         # $t5 = 0x000000ff

   # 2. addiu (sign-ext) / addu / sub (Group 10 random)
   addiu $s0, $zero, -5        # $s0 = 0xfffffffb (-5)
   addiu $s1, $zero, 12        # $s1 = 0x0000000c (12)
   addu  $s2, $s0, $s1         # $s2 = 0x00000007 (7)
   sub   $s3, $s1, $s2         # $s3 = 0x00000005 (5)
   sub   $s4, $s2, $s1         # $s4 = 0xfffffffb (-5)

   # 3. sll / srlv (Group 10 random, logical right shift)
   sll   $s5, $s3, 4           # $s5 = 0x00000050 (80)
   lui   $s6, 0xf000           # $s6 = 0xf0000000
   ori   $s7, $zero, 4         # $s7 = 4
   srlv  $t6, $s6, $s7         # $t6 = 0x0f000000 (logical shift, not sign-extended)

   # 4. $zero write protection test
   addiu $zero, $s1, 99        # $zero must remain 0, not in golden trace

   # 5. lw / sw / lb / sb (little-endian + sign-ext lb)
   lui   $a0, 0x8001           # $a0 = 0x80010000 (.data base)
   lw    $a1, 0($a0)           # $a1 = 0x12345678
   lw    $a2, 4($a0)           # $a2 = 0x89abcdef
   sw    $t0, 8($a0)           # [0x80010008] = 0x12345678
   lw    $a3, 8($a0)           # $a3 = 0x12345678
   ori   $v0, $zero, 0x80      # $v0 = 0x00000080 (negative as signed byte)
   sb    $v0, 12($a0)          # [0x8001000c] = 0x80
   lb    $v1, 12($a0)          # $v1 = 0xffffff80 (sign-extended)

   # 6. beq / bne / bltz (Group 10 random) + backward loop
   ori   $t7, $zero, 0         # $t7 = 0 (accumulator)
   addiu $t8, $zero, -3        # $t8 = -3 (loop counter)
loop:
   addiu $t7, $t7, 1           # $t7 += 1
   addiu $t8, $t8, 1           # $t8 += 1
   bltz  $t8, loop             # loop while $t8 < 0 (runs 3 times => $t7 = 3, $t8 = 0)

   beq   $t8, $zero, eq_ok     # taken ($t8 == 0)
   ori   $t9, $zero, 0xbad     # skipped
eq_ok:
   bne   $t7, $zero, ne_ok     # taken ($t7 == 3 != 0)
   ori   $t9, $zero, 0xbad     # skipped
ne_ok:
   ori   $ra, $zero, 0x7777    # test $ra (reg 31) write & display

   HIT_GOOD_TRAP
