#include "watchpoint.h"
#include "expr.h"
#include "temu.h"

#define NR_WP 32

static WP wp_pool[NR_WP];
static WP *head, *free_;

void init_wp_pool() {
	int i;
	for(i = 0; i < NR_WP; i ++) {
		wp_pool[i].NO = i;
		wp_pool[i].next = &wp_pool[i + 1];
		wp_pool[i].expr[0] = '\0';
		wp_pool[i].old_val = 0;
	}
	wp_pool[NR_WP - 1].next = NULL;

	head = NULL;
	free_ = wp_pool;
}

WP* new_wp(const char *expr_str, uint32_t val) {
	if(free_ == NULL) {
		printf("No free watchpoints available (max %d).\n", NR_WP);
		return NULL;
	}
	WP *wp = free_;
	free_ = free_->next;

	strncpy(wp->expr, expr_str, sizeof(wp->expr) - 1);
	wp->expr[sizeof(wp->expr) - 1] = '\0';
	wp->old_val = val;

	/* Insert at tail to keep watchpoint order clean */
	wp->next = NULL;
	if(head == NULL) {
		head = wp;
	} else {
		WP *cur = head;
		while(cur->next != NULL) {
			cur = cur->next;
		}
		cur->next = wp;
	}
	return wp;
}

bool free_wp(int no) {
	WP *prev = NULL;
	WP *cur = head;
	while(cur != NULL) {
		if(cur->NO == no) {
			if(prev == NULL) {
				head = cur->next;
			} else {
				prev->next = cur->next;
			}
			cur->expr[0] = '\0';
			cur->old_val = 0;
			cur->next = free_;
			free_ = cur;
			return true;
		}
		prev = cur;
		cur = cur->next;
	}
	return false;
}

void display_wp() {
	if(head == NULL) {
		printf("No watchpoints.\n");
		return;
	}
	printf("Num\tWhat\t\t\tValue\n");
	WP *cur = head;
	while(cur != NULL) {
		printf("%d\t%-20s\t0x%08x (%u)\n", cur->NO, cur->expr, cur->old_val, cur->old_val);
		cur = cur->next;
	}
}

bool check_watchpoints() {
	bool triggered = false;
	WP *cur = head;
	while(cur != NULL) {
		bool success = true;
		uint32_t new_val = expr(cur->expr, &success);
		if(success && new_val != cur->old_val) {
			printf("Watchpoint %d triggered at $pc = 0x%08x: %s\n", cur->NO, cpu.pc, cur->expr);
			printf("  Old value = 0x%08x (%u)\n", cur->old_val, cur->old_val);
			printf("  New value = 0x%08x (%u)\n", new_val, new_val);
			cur->old_val = new_val;
			triggered = true;
		}
		cur = cur->next;
	}
	return triggered;
}
