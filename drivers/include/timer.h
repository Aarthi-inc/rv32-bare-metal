#ifndef TIMER_H
#define TIMER_H

extern volatile unsigned int g_ticks;

void clint_init(void);
void timer_isr(void);

#endif
