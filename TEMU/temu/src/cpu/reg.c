#include "temu.h"
#include <stdlib.h>

CPU_state cpu;

const char *regfile[] = {"$zero", "$at", "$v0", "$v1", "$a0", "$a1", "$a2", "$a3", "$t0", "$t1", "$t2", "$t3", "$t4", "$t5", "$t6", "$t7", "$s0", "$s1", "$s2", "$s3", "$s4", "$s5", "$s6", "$s7", "$t8", "$t9", "$k0", "$k1", "$gp", "$sp", "$fp", "$ra"};

void display_reg() {
	int i;
	for(i = 0; i < 32; i ++) {
		printf("%-6s\t\t0x%08x\t\t%d\n", regfile[i], cpu.gpr[i]._32, (int32_t)cpu.gpr[i]._32);
	}

	printf("%-6s\t\t0x%08x\t\t%d\n", "$pc", cpu.pc, (int32_t)cpu.pc);
}

uint32_t isa_reg_str2val(const char *s, bool *success) {
	int i;
	*success = true;
	if(strcmp(s, "$pc") == 0) {
		return cpu.pc;
	}
	if(strcmp(s, "$hi") == 0) {
		return cpu.hi;
	}
	if(strcmp(s, "$lo") == 0) {
		return cpu.lo;
	}
	for(i = 0; i < 32; i ++) {
		if(strcmp(s, regfile[i]) == 0) {
			return cpu.gpr[i]._32;
		}
	}
	if(s[0] == '$' && s[1] >= '0' && s[1] <= '9') {
		char *endptr = NULL;
		long idx = strtol(s + 1, &endptr, 10);
		if(*endptr == '\0' && idx >= 0 && idx < 32) {
			return cpu.gpr[idx]._32;
		}
	}
	*success = false;
	return 0;
}

