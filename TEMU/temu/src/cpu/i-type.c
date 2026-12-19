#include "helper.h"
#include "monitor.h"
#include "reg.h"

extern uint32_t instr;
extern char assembly[80];

/* decode I-type instruction with unsigned immediate */
static void decode_imm_type(uint32_t instr) {
	op_src1->type = OP_TYPE_REG;
	op_src1->reg = (instr & RS_MASK) >> (RT_SIZE + IMM_SIZE);
	op_src1->val = reg_w(op_src1->reg);

	op_src2->type = OP_TYPE_IMM;
	op_src2->imm = instr & IMM_MASK;
	op_src2->val = op_src2->imm;

	op_dest->type = OP_TYPE_REG;
	op_dest->reg = (instr & RT_MASK) >> (IMM_SIZE);
	op_dest->val = reg_w(op_dest->reg);
}

/* decode I-type instruction with sign-extended immediate */
static void decode_simm_type(uint32_t instr) {
	op_src1->type = OP_TYPE_REG;
	op_src1->reg = (instr & RS_MASK) >> (RT_SIZE + IMM_SIZE);
	op_src1->val = reg_w(op_src1->reg);

	op_src2->type = OP_TYPE_IMM;
	op_src2->simm = (int32_t)(int16_t)(instr & IMM_MASK);
	op_src2->val = (uint32_t)op_src2->simm;

	op_dest->type = OP_TYPE_REG;
	op_dest->reg = (instr & RT_MASK) >> (IMM_SIZE);
	op_dest->val = reg_w(op_dest->reg);
}

/* bltz rs, offset (Group 10 random branch, no delay slot) */
make_helper(bltz) {
	decode_simm_type(instr);
	if((int32_t)op_src1->val < 0) {
		cpu.pc += (uint32_t)(op_src2->simm << 2);
	}
	sprintf(assembly, "bltz  %s,   0x%04x", REG_NAME(op_src1->reg), (uint32_t)(instr & IMM_MASK));
}

/* beq rs, rt, offset (no delay slot) */
make_helper(beq) {
	decode_simm_type(instr);
	if(op_src1->val == op_dest->val) {
		cpu.pc += (uint32_t)(op_src2->simm << 2);
	}
	sprintf(assembly, "beq   %s,   %s,   0x%04x", REG_NAME(op_src1->reg), REG_NAME(op_dest->reg), (uint32_t)(instr & IMM_MASK));
}

/* bne rs, rt, offset (no delay slot) */
make_helper(bne) {
	decode_simm_type(instr);
	if(op_src1->val != op_dest->val) {
		cpu.pc += (uint32_t)(op_src2->simm << 2);
	}
	sprintf(assembly, "bne   %s,   %s,   0x%04x", REG_NAME(op_src1->reg), REG_NAME(op_dest->reg), (uint32_t)(instr & IMM_MASK));
}

/* addiu rt, rs, imm */
make_helper(addiu) {
	decode_simm_type(instr);
	uint32_t res = op_src1->val + op_src2->val;
	if(op_dest->reg != 0) {
		reg_w(op_dest->reg) = res;
	}
	sprintf(assembly, "addiu %s,   %s,   %d", REG_NAME(op_dest->reg), REG_NAME(op_src1->reg), op_src2->simm);
}

/* andi rt, rs, imm */
make_helper(andi) {
	decode_imm_type(instr);
	uint32_t res = op_src1->val & op_src2->val;
	if(op_dest->reg != 0) {
		reg_w(op_dest->reg) = res;
	}
	sprintf(assembly, "andi  %s,   %s,   0x%04x", REG_NAME(op_dest->reg), REG_NAME(op_src1->reg), op_src2->imm);
}

/* ori rt, rs, imm */
make_helper(ori) {
	decode_imm_type(instr);
	uint32_t res = op_src1->val | op_src2->val;
	if(op_dest->reg != 0) {
		reg_w(op_dest->reg) = res;
	}
	sprintf(assembly, "ori   %s,   %s,   0x%04x", REG_NAME(op_dest->reg), REG_NAME(op_src1->reg), op_src2->imm);
}

/* lui rt, imm */
make_helper(lui) {
	decode_imm_type(instr);
	uint32_t res = op_src2->val << 16;
	if(op_dest->reg != 0) {
		reg_w(op_dest->reg) = res;
	}
	sprintf(assembly, "lui   %s,   0x%04x", REG_NAME(op_dest->reg), op_src2->imm);
}

/* lb rt, offset(rs) */
make_helper(lb) {
	decode_simm_type(instr);
	uint32_t vaddr = op_src1->val + op_src2->val;
	uint32_t paddr = vaddr_to_paddr(vaddr);
	int8_t byte_val = (int8_t)mem_read(paddr, 1);
	uint32_t res = (uint32_t)(int32_t)byte_val;
	if(op_dest->reg != 0) {
		reg_w(op_dest->reg) = res;
	}
	sprintf(assembly, "lb    %s,   %d(%s)", REG_NAME(op_dest->reg), op_src2->simm, REG_NAME(op_src1->reg));
}

/* lw rt, offset(rs) */
make_helper(lw) {
	decode_simm_type(instr);
	uint32_t vaddr = op_src1->val + op_src2->val;
	Assert((vaddr & 0x3) == 0, "lw address 0x%08x is not 4-byte aligned!", vaddr);
	uint32_t paddr = vaddr_to_paddr(vaddr);
	uint32_t res = mem_read(paddr, 4);
	if(op_dest->reg != 0) {
		reg_w(op_dest->reg) = res;
	}
	sprintf(assembly, "lw    %s,   %d(%s)", REG_NAME(op_dest->reg), op_src2->simm, REG_NAME(op_src1->reg));
}

/* sb rt, offset(rs) */
make_helper(sb) {
	decode_simm_type(instr);
	uint32_t vaddr = op_src1->val + op_src2->val;
	uint32_t paddr = vaddr_to_paddr(vaddr);
	mem_write(paddr, 1, op_dest->val & 0xff);
	sprintf(assembly, "sb    %s,   %d(%s)", REG_NAME(op_dest->reg), op_src2->simm, REG_NAME(op_src1->reg));
}

/* sw rt, offset(rs) */
make_helper(sw) {
	decode_simm_type(instr);
	uint32_t vaddr = op_src1->val + op_src2->val;
	Assert((vaddr & 0x3) == 0, "sw address 0x%08x is not 4-byte aligned!", vaddr);
	uint32_t paddr = vaddr_to_paddr(vaddr);
	mem_write(paddr, 4, op_dest->val);
	sprintf(assembly, "sw    %s,   %d(%s)", REG_NAME(op_dest->reg), op_src2->simm, REG_NAME(op_src1->reg));
}
