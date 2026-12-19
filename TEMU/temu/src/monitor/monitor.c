#include "temu.h"

#define ENTRY_START 0x80000000

char *exec_file;

void init_regex();
void init_wp_pool();
void init_ddr3();

FILE *log_fp = NULL;
FILE *trace_fp = NULL;

static void init_log() {
	log_fp = fopen("log.txt", "w");
	Assert(log_fp, "Can not open 'log.txt'");
}

static void init_trace() {
	trace_fp = fopen("golden_trace.txt", "w");
	Assert(trace_fp, "Can not open 'golden_trace.txt'");
}

static void welcome() {
	printf("Welcome to TEMU!\nThe executable is %s.\nFor help, type \"help\"\n",
			exec_file);
}

void init_monitor(int argc, char *argv[]) {
	/* Perform some global initialization */

	/* Open the log and golden trace files. */
	exec_file = (argc > 1) ? argv[1] : "(default)";
	init_log();
	init_trace();

	/* Compile the regular expressions. */
	init_regex();

	/* Initialize the watchpoint pool. */
	init_wp_pool();

	/* Display welcome message. */
	welcome();
}

static void load_entry() {
	size_t ret;

	FILE *fp = fopen("inst.bin", "rb");
	Assert(fp, "Can not open 'inst.bin'");
	fseek(fp, 0, SEEK_END);
	long file_size = ftell(fp);
	fseek(fp, 0, SEEK_SET);
	if(file_size > 0) {
		ret = fread((void *)(hw_mem + vaddr_to_paddr(ENTRY_START)), (size_t)file_size, 1, fp);
		assert(ret == 1);
	}
	fclose(fp);

	fp = fopen("data.bin", "rb");
	Assert(fp, "Can not open 'data.bin'");
	fseek(fp, 0, SEEK_END);
	file_size = ftell(fp);
	fseek(fp, 0, SEEK_SET);
	if(file_size > 0) {
		ret = fread((void *)(hw_mem + vaddr_to_paddr(ENTRY_START + 0x10000)), (size_t)file_size, 1, fp);
		assert(ret == 1);
	}
	fclose(fp);
}

void restart() {
	/* Perform some initialization to restart a program */

	/* Read the entry code into memory. */
	load_entry();

	/* Set the initial instruction pointer. */
	cpu.pc = ENTRY_START;

	/* Initialize DRAM. */
	init_ddr3();
}
