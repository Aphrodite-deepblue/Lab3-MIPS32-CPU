#ifndef __WATCHPOINT_H__
#define __WATCHPOINT_H__

#include "common.h"

typedef struct watchpoint {
	int NO;
	struct watchpoint *next;
	char expr[128];
	uint32_t old_val;
} WP;

void init_wp_pool();
WP* new_wp(const char *expr_str, uint32_t val);
bool free_wp(int no);
void display_wp();
bool check_watchpoints();

#endif
