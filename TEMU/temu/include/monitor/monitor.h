#ifndef __MONITOR_H__
#define __MONITOR_H__

#include <stdio.h>
#include <stdint.h>

enum { STOP, RUNNING, END };
extern int temu_state;

extern FILE *trace_fp;
void trace_record_reg_write(uint32_t reg_num, uint32_t val);

#endif
