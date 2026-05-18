/*
 * uart.c — NS16550A UART driver
 *
 * TX: polling (busy-wait until THRE, then write byte)
 * RX: interrupt-driven, bytes stored in a ring buffer
 *
 * NS16550A register map (DLAB=0, which is the reset state):
 *   offset 0 RBR: Receive Buffer Register  (read)
 *   offset 0 THR: Transmit Holding Register (write)
 *   offset 1 IER: Interrupt Enable Register
 *   offset 5 LSR: Line Status Register
 *
 * LSR bits:
 *   bit 0 DR   = 1 when received byte is ready to read
 *   bit 5 THRE = 1 when transmitter ready for next byte
 *
 * IER bits:
 *   bit 0 ERBFI = 1 enables RX data available interrupt
 *
 * Reference: NS16550A datasheet, QEMU source hw/riscv/virt.c
 */

#include "uart.h"

#define UART_BASE  0x10000000UL
#define UART_RBR   (*(volatile unsigned char *)(UART_BASE + 0))  /* read  */
#define UART_THR   (*(volatile unsigned char *)(UART_BASE + 0))  /* write */
#define UART_IER   (*(volatile unsigned char *)(UART_BASE + 1))
#define UART_LSR   (*(volatile unsigned char *)(UART_BASE + 5))
#define UART_DR    (1u << 0)   /* LSR: data ready   */
#define UART_THRE  (1u << 5)   /* LSR: TX ready     */

/* ── Ring buffer ──────────────────────────────────────────────────────────────
   head: written by uart_rx_isr (interrupt context)
   tail: read   by uart_getc    (main context)
   Both volatile so the compiler always reads from memory.               */
#define RX_BUF_SIZE  64

static char          rx_buf[RX_BUF_SIZE];
static volatile unsigned int rx_head = 0;
static volatile unsigned int rx_tail = 0;

/* ── Init ─────────────────────────────────────────────────────────────────────
   Enable RX interrupt. TX needs no setup — QEMU pre-inits baud rate.   */
void uart_init(void)
{
    UART_IER = 0x01;   /* ERBFI: fire interrupt when RX byte arrives */
}

/* ── TX (polling) ─────────────────────────────────────────────────────────── */
void uart_putc(char c)
{
    while (!(UART_LSR & UART_THRE)) {}
    UART_THR = (unsigned char)c;
}

void uart_puts(const char *s)
{
    while (*s) uart_putc(*s++);
}

void uart_print_hex(unsigned int v)
{
    uart_puts("0x");
    for (int i = 7; i >= 0; i--) {
        unsigned int nibble = (v >> (i * 4)) & 0xFu;
        uart_putc(nibble < 10u ? '0' + nibble : 'a' + nibble - 10u);
    }
}

/* ── RX ISR — called from ext_irq_handler when PLIC says UART fired ──────────
   Drain all available bytes into the ring buffer.
   Called in interrupt context — must not block.                         */
void uart_rx_isr(void)
{
    while (UART_LSR & UART_DR) {
        char c = (char)UART_RBR;
        unsigned int next = (rx_head + 1) % RX_BUF_SIZE;
        if (next != rx_tail) {          /* drop byte if buffer full */
            rx_buf[rx_head] = c;
            rx_head = next;
        }
    }
}

/* ── uart_getc — read one byte from ring buffer ──────────────────────────────
   Returns the byte as unsigned char, or -1 if buffer is empty.
   Call from main loop (not from ISR).                                   */
int uart_getc(void)
{
    if (rx_head == rx_tail) return -1;
    char c = rx_buf[rx_tail];
    rx_tail = (rx_tail + 1) % RX_BUF_SIZE;
    return (unsigned char)c;
}
