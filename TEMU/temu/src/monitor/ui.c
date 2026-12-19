#include "monitor.h"
#include "temu.h"
#include "expr.h"
#include "watchpoint.h"

#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <ctype.h>
#ifndef _WIN32
#include <readline/readline.h>
#include <readline/history.h>
#endif

void cpu_exec(uint32_t);

/* We use the `readline' library on Linux, and fallback to fgets on Windows. */
char* rl_gets() {
	static char *line_read = NULL;

	if (line_read) {
		free(line_read);
		line_read = NULL;
	}

#ifdef _WIN32
	static char buf[512];
	printf("(temu) ");
	fflush(stdout);
	if (fgets(buf, sizeof(buf), stdin) == NULL) {
		return NULL;
	}
	size_t len = strlen(buf);
	while (len > 0 && (buf[len - 1] == '\n' || buf[len - 1] == '\r')) {
		buf[--len] = '\0';
	}
	line_read = (char *)malloc(len + 1);
	if (line_read) {
		memcpy(line_read, buf, len + 1);
	}
#else
	line_read = readline("(temu) ");

	if (line_read && *line_read) {
		add_history(line_read);
	}
#endif

	return line_read;
}

static int cmd_c(char *args) {
	(void)args;
	cpu_exec(-1);
	return 0;
}

static int cmd_q(char *args) {
	(void)args;
	return -1;
}

static int cmd_si(char *args) {
	uint32_t n = 1;
	if(args != NULL) {
		char *arg = strtok(args, " \t");
		if(arg != NULL) {
			char *endptr = NULL;
			long val = strtol(arg, &endptr, 10);
			if(*endptr != '\0' || val <= 0) {
				printf("Invalid step count: '%s'\n", arg);
				return 0;
			}
			n = (uint32_t)val;
		}
	}
	cpu_exec(n);
	return 0;
}

static int cmd_info(char *args) {
	if(args == NULL) {
		printf("Usage: info r | info w\n");
		return 0;
	}
	char *subcmd = strtok(args, " \t");
	if(subcmd == NULL) {
		printf("Usage: info r | info w\n");
		return 0;
	}
	if(strcmp(subcmd, "r") == 0) {
		display_reg();
	} else if(strcmp(subcmd, "w") == 0) {
		display_wp();
	} else {
		printf("Unknown info subcommand '%s'. Use 'info r' or 'info w'.\n", subcmd);
	}
	return 0;
}

static int cmd_x(char *args) {
	if(args == NULL) {
		printf("Usage: x N EXPR\n");
		return 0;
	}
	while(isspace((unsigned char)*args)) { args ++; }
	char *args_end = args + strlen(args);
	char *n_str = strtok(args, " \t");
	if(n_str == NULL) {
		printf("Usage: x N EXPR\n");
		return 0;
	}
	char *endptr = NULL;
	long n = strtol(n_str, &endptr, 10);
	if(*endptr != '\0' || n <= 0) {
		printf("Invalid count N: '%s'\n", n_str);
		return 0;
	}

	char *expr_str = n_str + strlen(n_str) + 1;
	if(expr_str >= args_end) {
		printf("Usage: x N EXPR\n");
		return 0;
	}
	while(expr_str < args_end && isspace((unsigned char)*expr_str)) {
		expr_str ++;
	}
	if(*expr_str == '\0') {
		printf("Usage: x N EXPR\n");
		return 0;
	}

	bool success = true;
	uint32_t vaddr = expr(expr_str, &success);
	if(!success) {
		printf("Failed to evaluate expression: '%s'\n", expr_str);
		return 0;
	}

	long i;
	for(i = 0; i < n; i ++) {
		uint32_t cur_vaddr = vaddr + (uint32_t)(i * 4);
		uint32_t paddr = vaddr_to_paddr(cur_vaddr);
		if(paddr + 4 > HW_MEM_SIZE) {
			printf("0x%08x: <out of memory range>\n", cur_vaddr);
			break;
		}
		uint32_t data = mem_read(paddr, 4);
		printf("0x%08x:  0x%08x   [%02x %02x %02x %02x]\n",
			cur_vaddr, data,
			data & 0xff, (data >> 8) & 0xff, (data >> 16) & 0xff, (data >> 24) & 0xff);
	}
	return 0;
}

static int cmd_w(char *args) {
	if(args == NULL) {
		printf("Usage: w EXPR\n");
		return 0;
	}
	while(isspace((unsigned char)*args)) { args ++; }
	if(*args == '\0') {
		printf("Usage: w EXPR\n");
		return 0;
	}

	bool success = true;
	uint32_t val = expr(args, &success);
	if(!success) {
		printf("Failed to evaluate watchpoint expression: '%s'\n", args);
		return 0;
	}

	WP *wp = new_wp(args, val);
	if(wp != NULL) {
		printf("Watchpoint %d set: %s (current value = 0x%08x)\n", wp->NO, wp->expr, wp->old_val);
	}
	return 0;
}

static int cmd_d(char *args) {
	if(args == NULL) {
		printf("Usage: d N\n");
		return 0;
	}
	char *arg = strtok(args, " \t");
	if(arg == NULL) {
		printf("Usage: d N\n");
		return 0;
	}
	char *endptr = NULL;
	long no = strtol(arg, &endptr, 10);
	if(*endptr != '\0' || no < 0) {
		printf("Invalid watchpoint number: '%s'\n", arg);
		return 0;
	}
	if(free_wp((int)no)) {
		printf("Watchpoint %ld deleted.\n", no);
	} else {
		printf("Watchpoint %ld not found.\n", no);
	}
	return 0;
}

static int cmd_help(char *args);

static struct {
	char *name;
	char *description;
	int (*handler) (char *);
} cmd_table [] = {
	{ "help", "Display informations about all supported commands", cmd_help },
	{ "c", "Continue the execution of the program", cmd_c },
	{ "q", "Exit TEMU", cmd_q },
	{ "si", "Step execute N instructions (default 1): si [N]", cmd_si },
	{ "info", "Print program status: info r (registers) | info w (watchpoints)", cmd_info },
	{ "x", "Examine memory: x N EXPR", cmd_x },
	{ "w", "Set a watchpoint: w EXPR", cmd_w },
	{ "d", "Delete watchpoint N: d N", cmd_d }
};

#define NR_CMD (sizeof(cmd_table) / sizeof(cmd_table[0]))

static int cmd_help(char *args) {
	/* extract the first argument */
	char *arg = strtok(args, " \t");
	int i;

	if(arg == NULL) {
		/* no argument given */
		for(i = 0; i < NR_CMD; i ++) {
			printf("%s - %s\n", cmd_table[i].name, cmd_table[i].description);
		}
	}
	else {
		for(i = 0; i < NR_CMD; i ++) {
			if(strcmp(arg, cmd_table[i].name) == 0) {
				printf("%s - %s\n", cmd_table[i].name, cmd_table[i].description);
				return 0;
			}
		}
		printf("Unknown command '%s'\n", arg);
	}
	return 0;
}

void ui_mainloop() {
	while(1) {
		char *str = rl_gets();
		if(str == NULL) { break; }
		char *str_end = str + strlen(str);

		/* extract the first token as the command */
		char *cmd = strtok(str, " \t");
		if(cmd == NULL) { continue; }

		/* treat the remaining string as the arguments,
		 * which may need further parsing
		 */
		char *args = cmd + strlen(cmd) + 1;
		if(args >= str_end) {
			args = NULL;
		}

		int i;
		for(i = 0; i < NR_CMD; i ++) {
			if(strcmp(cmd, cmd_table[i].name) == 0) {
				if(cmd_table[i].handler(args) < 0) { return; }
				break;
			}
		}

		if(i == NR_CMD) { printf("Unknown command '%s'\n", cmd); }
	}
}
