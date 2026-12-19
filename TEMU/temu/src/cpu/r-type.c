#include "helper.h"
#include "monitor.h"
#include "reg.h"

extern uint32_t instr;
extern char assembly[80];

/* decode R-type instruction */
static void decode_r_type(uint32_t instr) {
	op_src1->type = OP_TYPE_REG;
	op_src1->reg = (instr & RS_MASK) >> (RT_SIZE + IMM_SIZE);
	op_src1->val = reg_w(op_src1->reg);

	op_src2->type = OP_TYPE_REG;
	op_src2->reg = (instr & RT_MASK) >> (RD_SIZE + SHAMT_SIZE + FUNC_SIZE);
	op_src2->val = reg_w(op_src2->reg);

	op_dest->type = OP_TYPE_REG;
	op_dest->reg = (instr & RD_MASK) >> (SHAMT_SIZE + FUNC_SIZE);
}

/* sll rd, rt, sa */
make_helper(sll) {
	decode_r_type(instr);
	uint32_t sa = (instr & SHAMT_MASK) >> FUNC_SIZE;
	uint32_t res = op_src2->val << sa;
	if(op_dest->reg != 0) {
		reg_w(op_dest->reg) = res;
	}
	if(instr == 0) {
		sprintf(assembly, "nop");
	} else {
		sprintf(assembly, "sll   %s,   %s,   %u", REG_NAME(op_dest->reg), REG_NAME(op_src2->reg), sa);
	}
}

/* srlv rd, rt, rs (Group 10 random shift) */
make_helper(srlv) {
	decode_r_type(instr);
	uint32_t shift = op_src1->val & 0x1f;
	uint32_t res = op_src2->val >> shift;
	if(op_dest->reg != 0) {
		reg_w(op_dest->reg) = res;
	}
	sprintf(assembly, "srlv  %s,   %s,   %s", REG_NAME(op_dest->reg), REG_NAME(op_src2->reg), REG_NAME(op_src1->reg));
}

/* addu rd, rs, rt */
make_helper(addu) {
	decode_r_type(instr);
	uint32_t res = op_src1->val + op_src2->val;
	if(op_dest->reg != 0) {
		reg_w(op_dest->reg) = res;
	}
	sprintf(assembly, "addu  %s,   %s,   %s", REG_NAME(op_dest->reg), REG_NAME(op_src1->reg), REG_NAME(op_src2->reg));
}

/* sub rd, rs, rt (Group 10 random arithmetic) */
make_helper(sub) {
	decode_r_type(instr);
	uint32_t res = (uint32_t)((int32_t)op_src1->val - (int32_t)op_src2->val);
	if(op_dest->reg != 0) {
		reg_w(op_dest->reg) = res;
	}
	sprintf(assembly, "sub   %s,   %s,   %s", REG_NAME(op_dest->reg), REG_NAME(op_src1->reg), REG_NAME(op_src2->reg));
}

/* and rd, rs, rt */
make_helper(and) {
	decode_r_type(instr);
	uint32_t res = op_src1->val & op_src2->val;
	if(op_dest->reg != 0) {
		reg_w(op_dest->reg) = res;
	}
	sprintf(assembly, "and   %s,   %s,   %s", REG_NAME(op_dest->reg), REG_NAME(op_src1->reg), REG_NAME(op_src2->reg));
}

/* or rd, rs, rt */
make_helper(or) {
	decode_r_type(instr);
	uint32_t res = op_src1->val | op_src2->val;
	if(op_dest->reg != 0) {
		reg_w(op_dest->reg) = res;
	}
	sprintf(assembly, "or    %s,   %s,   %s", REG_NAME(op_dest->reg), REG_NAME(op_src1->reg), REG_NAME(op_src2->reg));
}

/* xor rd, rs, rt */
make_helper(xor) {
	decode_r_type(instr);
	uint32_t res = op_src1->val ^ op_src2->val;
	if(op_dest->reg != 0) {
		reg_w(op_dest->reg) = res;
	}
	sprintf(assembly, "xor   %s,   %s,   %s", REG_NAME(op_dest->reg), REG_NAME(op_src1->reg), REG_NAME(op_src2->reg));
}
