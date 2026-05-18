/*
 * main.c — application entry point
 *
 * Initialises all peripherals, enables interrupts, then runs the main loop:
 *   - Prints a tick count every 100ms (CLINT timer interrupt)
 *   - Echoes any byte received over UART (PLIC + UART RX interrupt)
 */

#include "uart.h"
#include "timer.h"
#include "plic.h"

volatile int g_data_test = 0xABCD1234;
volatile int g_bss_test;

static void uart_print_dec(unsigned int v)
{
    char buf[10];
    int  i = 0;
    if (v == 0) { uart_putc('0'); return; }
    while (v) { buf[i++] = '0' + (v % 10); v /= 10; }
    while (i--) uart_putc(buf[i]);
}

/*
 * ext_irq_handler — called from machine_ext_entry in vectors.S.
 * Claim the PLIC to get the source, dispatch, then complete.
 * This is the application-level dispatch — it knows which drivers are wired up.
 */
void ext_irq_handler(void)
{
    unsigned int source = plic_claim();
    if (source == PLIC_SOURCE_UART)
        uart_rx_isr();
    plic_complete(source);
}

int main(void)
{
    uart_puts("Hello from RV32!\r\n");

    /* init peripherals */
    uart_init();        /* enable UART RX interrupt in IER                  */
    clint_init();       /* arm CLINT timer: mtimecmp = mtime + INTERVAL     */
    plic_init();        /* set UART priority, enable source, threshold = 0  */

    /* enable per-source interrupt bits in mie
       bit 7  = MTIE (machine timer)
       bit 11 = MEIE (machine external — routes through PLIC)
       csrsi only takes 5-bit immediate, so use csrrs with a register      */
    unsigned int irqs = (1u << 7) | (1u << 11);
    __asm__ volatile ("csrrs zero, mie, %0" : : "r"(irqs));

    uart_puts("Type anything to echo it back.\r\n");

    unsigned int last_tick = 0;
    while (1) {
        /* print elapsed time every 30 seconds */
        unsigned int t = g_ticks;
        if (t != last_tick) {
            last_tick = t;
            uart_print_dec(t * 30);
            uart_puts(" seconds\r\n");
        }

        /* echo received bytes with brackets so it's clear what came back */
        int c = uart_getc();
        if (c >= 0) {
            uart_putc('[');
            uart_putc((char)c);
            uart_putc(']');
        }
    }

    return 0;
}
