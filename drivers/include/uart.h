#ifndef UART_H
#define UART_H

void uart_init(void);
void uart_putc(char c);
void uart_puts(const char *s);
void uart_print_hex(unsigned int v);
void uart_rx_isr(void);
int  uart_getc(void);   /* returns -1 if ring buffer empty */

#endif
