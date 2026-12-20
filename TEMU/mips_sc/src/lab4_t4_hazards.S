#include "trap.h"
# Stage 1 Test 4: Pipeline Hazards (EX->EX, MEM->EX, WB->ID, Load-Use ALU/Shift/Branch/Store)
    .set noreorder
    .set noat
    .globl main
    .text
main:
    lui   $s0, 0x8001
    # Back-to-back ALU forwarding (EX->EX & MEM->EX & WB->ID)
    ori   $t0, $zero, 5
    addu  $t1, $t0, $t0          # EX->EX: 10
    addu  $t2, $t1, $t0          # EX->EX(t1) + MEM->EX(t0): 15
    sub   $t3, $t2, $t0          # EX->EX(t2) + WB->ID(t0): 10
    xor   $t4, $t3, $t1          # 10 ^ 10 = 0
    addiu $t5, $t3, 2            # 12
    sll   $t6, $t5, 1            # EX->EX into sll rt: 24
    ori   $t7, $zero, 2
    srlv  $s1, $t6, $t7          # EX->EX(t7=rs) + MEM->EX(t6=rt): 24 >> 2 = 6

    # Store data forwarding (ALU -> sw immediately)
    lui   $a0, 0xdead
    ori   $a0, $a0, 0xbeef
    sw    $a0, 0($s0)            # EX->EX store data forward!

    # Load-Use -> ALU (1-cycle stall + MEM->EXE forward)
    lw    $a1, 0($s0)
    addiu $a2, $a1, 1            # 0xdeadbef0

    # Load-Use -> Shift (sll & srlv)
    ori   $a3, $zero, 4
    sw    $a3, 4($s0)
    lw    $s2, 4($s0)
    srlv  $s3, $a2, $s2          # Load-Use on rs: 0x0deadbef
    lw    $s4, 0($s0)
    sll   $s5, $s4, 4            # Load-Use on rt: 0xeadbeef0

    # Load-Use -> Store data & Store base address
    lw    $s6, 0($s0)
    sw    $s6, 8($s0)            # Load-Use into store data!
    lw    $s7, 8($s0)            # verify == 0xdeadbeef

    # Load-Use -> Branch (beq, bne, bltz immediately after lw/lb)
    addiu $t8, $zero, -5
    sw    $t8, 12($s0)
    lw    $t9, 12($s0)
    bltz  $t9, lu_br_ok          # Load-Use into bltz!
    ori   $v0, $zero, 0xbad      # must be skipped
lu_br_ok:
    ori   $v0, $zero, 0x111
    lw    $t9, 8($s0)
    bne   $t9, $a0, lu_br_bad    # Load-Use into bne (not taken)
    ori   $v0, $v0, 0x222        # v0 = 0x333
    lw    $t9, 8($s0)
    beq   $t9, $a0, lu_done      # Load-Use into beq (taken)
lu_br_bad:
    ori   $v0, $zero, 0x999
lu_done:
    # Verify $zero cannot forward non-zero value
    ori   $zero, $zero, 0x1234
    addu  $v1, $zero, $v0        # must be 0x333
    HIT_GOOD_TRAP
halt:
    b     halt
    nop
