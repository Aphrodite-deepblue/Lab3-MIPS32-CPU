#include "monitor.h"
#include "debug.h"

void init_monitor(int, char *[]);
void restart();
void ui_mainloop();

int main(int argc, char *argv[]) {

	/* Disable stdout buffering so interactive pipes (e.g. GUI) receive prompts immediately. */
	setvbuf(stdout, NULL, _IONBF, 0);

	/* Initialize the monitor. */
	init_monitor(argc, argv);

	/* Initialize the virtual computer system. */
	restart();

	/* Receive commands from user. */
	ui_mainloop();

	if(trace_fp != NULL) {
		fclose(trace_fp);
		trace_fp = NULL;
	}
	if(log_fp != NULL) {
		fclose(log_fp);
		log_fp = NULL;
	}

	return 0;
}
