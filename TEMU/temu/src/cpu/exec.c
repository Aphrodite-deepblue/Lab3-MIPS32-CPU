#include "helper.h"
#include "all-instr.h"

typedef void (*op_fun)(uint32_t);
static make_helper(_2byte_esc);
static make_helper(_regimm_esc);

Operands ops_decoded;
uint32_t instr;

op_fun opcode_table [64] = {
/* 0x00 */	_2byte_esc, _regimm_esc, inv, inv,
/* 0x04 */	beq, bne, inv, inv,
/* 0x08 */	inv, addiu, inv, inv,
/* 0x0c */	andi, ori, inv, lui,
/* 0x10 */	inv, inv, temu_trap, inv,
/* 0x14 */	inv, inv, inv, inv,
/* 0x18 */	inv, inv, inv, inv,
/* 0x1c */	inv, inv, inv, inv,
/* 0x20 */	lb, inv, inv, lw,
/* 0x24 */	inv, inv, inv, inv,
/* 0x28 */	sb, inv, inv, sw,
/* 0x2c */	inv, inv, inv, inv,
/* 0x30 */	inv, inv, inv, inv,
/* 0x34 */	inv, inv, inv, inv,
/* 0x38 */	inv, inv, inv, inv,
/* 0x3c */	inv, inv, inv, inv
};

op_fun _2byte_opcode_table [64] = {
/* 0x00 */	sll, inv, inv, inv,
/* 0x04 */	inv, inv, srlv, inv,
/* 0x08 */	inv, inv, inv, inv,
/* 0x0c */	inv, inv, inv, inv,
/* 0x10 */	inv, inv, inv, inv,
/* 0x14 */	inv, inv, inv, inv,
/* 0x18 */	inv, inv, inv, inv,
/* 0x1c */	inv, inv, inv, inv,
/* 0x20 */	inv, addu, sub, inv,
/* 0x24 */	and, or, xor, inv,
/* 0x28 */	inv, inv, inv, inv,
/* 0x2c */	inv, inv, inv, inv,
/* 0x30 */	inv, inv, inv, inv,
/* 0x34 */	inv, inv, inv, inv,
/* 0x38 */	inv, inv, inv, inv,
/* 0x3c */	inv, inv, inv, inv
};

make_helper(exec) {
	instr = instr_fetch(pc, 4);
	ops_decoded.opcode = instr >> 26;
	opcode_table[ ops_decoded.opcode ](pc);
}

static make_helper(_2byte_esc) {
	ops_decoded.func = instr & FUNC_MASK;
	_2byte_opcode_table[ops_decoded.func](pc);
}

static make_helper(_regimm_esc) {
	uint32_t rt = (instr & RT_MASK) >> IMM_SIZE;
	if(rt == 0x00) {
		bltz(pc);
	} else {
		inv(pc);
	}
}
