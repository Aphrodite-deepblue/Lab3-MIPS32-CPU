#include "monitor.h"
#include "helper.h"
#include "watchpoint.h"

/* The assembly code of instructions executed is only output to the screen
 * when the number of instructions executed is less than this value.
 * This is useful when you use the `si' command.
 * You can modify this value as you want.
 */
#define MAX_INSTR_TO_PRINT 10

int temu_state = STOP;

static bool trace_wen = false;
static uint32_t trace_wnum = 0;
static uint32_t trace_wdata = 0;

void trace_record_reg_write(uint32_t reg_num, uint32_t val) {
	if(reg_num != 0) {
		trace_wen = true;
		trace_wnum = reg_num;
		trace_wdata = val;
	}
}

void exec(uint32_t);

char assembly[80];
char asm_buf[128];

void print_bin_instr(uint32_t pc) {
	int i;
	int l = sprintf(asm_buf, "%8x:   ", pc);
	for(i = 3; i >= 0; i --) {
		l += sprintf(asm_buf + l, "%02x ", instr_fetch(pc + i, 1));
	}
	sprintf(asm_buf + l, "%*.s", 8, "");
}

/* Simulate how the MiniMIPS32 CPU works. */
void cpu_exec(volatile uint32_t n) {
	
	uint32_t pc;
	if(temu_state == END) {
		printf("Program execution has ended. To restart the program, exit TEMU and run again.\n");
		return;
	}
	temu_state = RUNNING;

#ifdef DEBUG
	volatile uint32_t n_temp = n;
#endif

	for(; n > 0; n --) {

		uint32_t vaddr_pc = cpu.pc;
		pc = vaddr_to_paddr(cpu.pc);  // map virtual address to physical address by clearing MSB
		trace_wen = false;
		
#ifdef DEBUG
		uint32_t pc_temp = pc;
		if((n & 0xffff) == 0) {
			
			fputc('.', stderr);
		}
#endif

		/* Execute one instruction, including instruction fetch,
		 * instruction decode, and the actual execution. */
		exec(pc);

		/* Enforce $zero == 0 */
		cpu.gpr[0]._32 = 0;

		/* Write Golden Trace for instructions writing a non-zero register */
		if(trace_wen && trace_fp != NULL) {
			fprintf(trace_fp, "%08x\t%02d\t%08x\n", vaddr_pc, trace_wnum, trace_wdata);
			fflush(trace_fp);
		}

		cpu.pc += 4;

#ifdef DEBUG
		print_bin_instr(pc_temp);
		strcat(asm_buf, assembly);
		Log_write("%s\n", asm_buf);
		if(n_temp < MAX_INSTR_TO_PRINT) {
			printf("%s\n", asm_buf);
		}
#endif

		/* Check watchpoints after each instruction. */
		if(check_watchpoints() && temu_state == RUNNING) {
			temu_state = STOP;
		}

		if(temu_state != RUNNING) { return; }
	}

	if(temu_state == RUNNING) { temu_state = STOP; }
}
