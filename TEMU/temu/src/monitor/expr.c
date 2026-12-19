#include "temu.h"
#include <ctype.h>
#include <stdlib.h>

enum {
	TK_NOTYPE = 256,
	TK_HEX,
	TK_DEC,
	TK_REG,
	TK_EQ,
	TK_NEQ,
	TK_AND,
	TK_OR,
	TK_NOT,
	TK_NEG,
	TK_DEREF
};

typedef struct token {
	int type;
	char str[32];
} Token;

#define MAX_TOKENS 128
static Token tokens[MAX_TOKENS];
static int nr_token;

void init_regex() {
	/* Pure C lexer is used; no POSIX regex compilation required. */
}

static bool is_value_token(int type) {
	return type == TK_HEX || type == TK_DEC || type == TK_REG || type == ')';
}

static bool make_token(const char *e) {
	int pos = 0;
	nr_token = 0;

	while(e[pos] != '\0') {
		if(isspace((unsigned char)e[pos])) {
			pos ++;
			continue;
		}

		if(nr_token >= MAX_TOKENS) {
			printf("Expression too long (max %d tokens)\n", MAX_TOKENS);
			return false;
		}

		/* Two-character operators */
		if(e[pos] == '=' && e[pos + 1] == '=') {
			tokens[nr_token].type = TK_EQ;
			strcpy(tokens[nr_token].str, "==");
			nr_token ++;
			pos += 2;
			continue;
		}
		if(e[pos] == '!' && e[pos + 1] == '=') {
			tokens[nr_token].type = TK_NEQ;
			strcpy(tokens[nr_token].str, "!=");
			nr_token ++;
			pos += 2;
			continue;
		}
		if(e[pos] == '&' && e[pos + 1] == '&') {
			tokens[nr_token].type = TK_AND;
			strcpy(tokens[nr_token].str, "&&");
			nr_token ++;
			pos += 2;
			continue;
		}
		if(e[pos] == '|' && e[pos + 1] == '|') {
			tokens[nr_token].type = TK_OR;
			strcpy(tokens[nr_token].str, "||");
			nr_token ++;
			pos += 2;
			continue;
		}

		/* Hexadecimal number: 0x... or 0X... */
		if(e[pos] == '0' && (e[pos + 1] == 'x' || e[pos + 1] == 'X')) {
			int start = pos;
			pos += 2;
			if(!isxdigit((unsigned char)e[pos])) {
				printf("Invalid hex number at position %d\n", start);
				return false;
			}
			while(isxdigit((unsigned char)e[pos])) {
				pos ++;
			}
			int len = pos - start;
			if(len >= 32) {
				printf("Hex literal too long at position %d\n", start);
				return false;
			}
			tokens[nr_token].type = TK_HEX;
			memcpy(tokens[nr_token].str, e + start, len);
			tokens[nr_token].str[len] = '\0';
			nr_token ++;
			continue;
		}

		/* Decimal number */
		if(isdigit((unsigned char)e[pos])) {
			int start = pos;
			while(isdigit((unsigned char)e[pos])) {
				pos ++;
			}
			int len = pos - start;
			if(len >= 32) {
				printf("Decimal literal too long at position %d\n", start);
				return false;
			}
			tokens[nr_token].type = TK_DEC;
			memcpy(tokens[nr_token].str, e + start, len);
			tokens[nr_token].str[len] = '\0';
			nr_token ++;
			continue;
		}

		/* Register name: $zero, $t0, $pc, $0 .. $31 */
		if(e[pos] == '$') {
			int start = pos;
			pos ++;
			if(!isalnum((unsigned char)e[pos])) {
				printf("Invalid register name at position %d\n", start);
				return false;
			}
			while(isalnum((unsigned char)e[pos])) {
				pos ++;
			}
			int len = pos - start;
			if(len >= 32) {
				printf("Register name too long at position %d\n", start);
				return false;
			}
			tokens[nr_token].type = TK_REG;
			memcpy(tokens[nr_token].str, e + start, len);
			tokens[nr_token].str[len] = '\0';
			nr_token ++;
			continue;
		}

		/* Single-character operators and parentheses */
		if(e[pos] == '+' || e[pos] == '-' || e[pos] == '*' || e[pos] == '/' ||
		   e[pos] == '(' || e[pos] == ')' || e[pos] == '!') {
			tokens[nr_token].type = (e[pos] == '!') ? TK_NOT : e[pos];
			tokens[nr_token].str[0] = e[pos];
			tokens[nr_token].str[1] = '\0';
			nr_token ++;
			pos ++;
			continue;
		}

		printf("No match at position %d\n%s\n%*s^\n", pos, e, pos, "");
		return false;
	}

	/* Distinguish unary '-' and '*' from binary operators */
	int i;
	for(i = 0; i < nr_token; i ++) {
		if(tokens[i].type == '-' && (i == 0 || !is_value_token(tokens[i - 1].type))) {
			tokens[i].type = TK_NEG;
		} else if(tokens[i].type == '*' && (i == 0 || !is_value_token(tokens[i - 1].type))) {
			tokens[i].type = TK_DEREF;
		}
	}

	return true;
}

static bool check_parentheses(int p, int q) {
	if(tokens[p].type != '(' || tokens[q].type != ')') {
		return false;
	}
	int depth = 0;
	int i;
	for(i = p; i <= q; i ++) {
		if(tokens[i].type == '(') {
			depth ++;
		} else if(tokens[i].type == ')') {
			depth --;
		}
		if(depth == 0 && i < q) {
			return false;
		}
		if(depth < 0) {
			return false;
		}
	}
	return depth == 0;
}

static int op_precedence(int type) {
	switch(type) {
		case TK_OR:  return 1;
		case TK_AND: return 2;
		case TK_EQ:
		case TK_NEQ: return 3;
		case '+':
		case '-':    return 4;
		case '*':
		case '/':    return 5;
		default:     return 99;
	}
}

static uint32_t eval(int p, int q, bool *success) {
	if(!(*success)) {
		return 0;
	}
	if(p > q) {
		*success = false;
		return 0;
	}
	if(p == q) {
		if(tokens[p].type == TK_HEX) {
			return (uint32_t)strtoul(tokens[p].str, NULL, 16);
		}
		if(tokens[p].type == TK_DEC) {
			return (uint32_t)strtoul(tokens[p].str, NULL, 10);
		}
		if(tokens[p].type == TK_REG) {
			uint32_t val = isa_reg_str2val(tokens[p].str, success);
			if(!(*success)) {
				printf("Unknown register: %s\n", tokens[p].str);
			}
			return val;
		}
		*success = false;
		return 0;
	}

	if(check_parentheses(p, q)) {
		return eval(p + 1, q - 1, success);
	}

	/* Find main binary operator (lowest precedence, rightmost) */
	int op_pos = -1;
	int min_prec = 99;
	int depth = 0;
	int i;
	for(i = p; i <= q; i ++) {
		if(tokens[i].type == '(') {
			depth ++;
		} else if(tokens[i].type == ')') {
			depth --;
			if(depth < 0) {
				*success = false;
				return 0;
			}
		} else if(depth == 0) {
			int prec = op_precedence(tokens[i].type);
			if(prec <= min_prec && prec < 99) {
				min_prec = prec;
				op_pos = i;
			}
		}
	}

	if(depth != 0) {
		*success = false;
		return 0;
	}

	/* If no binary operator found, check unary prefix operator */
	if(op_pos == -1) {
		if(tokens[p].type == TK_NEG) {
			return (uint32_t)(-(int32_t)eval(p + 1, q, success));
		}
		if(tokens[p].type == TK_NOT) {
			return !eval(p + 1, q, success);
		}
		if(tokens[p].type == TK_DEREF) {
			uint32_t vaddr = eval(p + 1, q, success);
			if(!(*success)) { return 0; }
			uint32_t paddr = vaddr_to_paddr(vaddr);
			if(paddr + 4 > HW_MEM_SIZE) {
				printf("Memory dereference out of range: 0x%08x\n", vaddr);
				*success = false;
				return 0;
			}
			return mem_read(paddr, 4);
		}
		*success = false;
		return 0;
	}

	uint32_t val1 = eval(p, op_pos - 1, success);
	uint32_t val2 = eval(op_pos + 1, q, success);
	if(!(*success)) {
		return 0;
	}

	switch(tokens[op_pos].type) {
		case '+':    return val1 + val2;
		case '-':    return val1 - val2;
		case '*':    return val1 * val2;
		case '/':
			if(val2 == 0) {
				printf("Division by zero in expression\n");
				*success = false;
				return 0;
			}
			return val1 / val2;
		case TK_EQ:  return val1 == val2;
		case TK_NEQ: return val1 != val2;
		case TK_AND: return val1 && val2;
		case TK_OR:  return val1 || val2;
		default:
			*success = false;
			return 0;
	}
}

uint32_t expr(char *e, bool *success) {
	if(e == NULL) {
		*success = false;
		return 0;
	}
	if(!make_token(e) || nr_token == 0) {
		*success = false;
		return 0;
	}

	*success = true;
	return eval(0, nr_token - 1, success);
}
