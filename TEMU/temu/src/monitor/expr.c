#include "temu.h"

void init_regex() {
	/* Pure C lexer is used in expr.c; no POSIX regex compilation needed. */
}

uint32_t expr(char *e, bool *success) {
	(void)e;
	*success = false;
	return 0;
}
