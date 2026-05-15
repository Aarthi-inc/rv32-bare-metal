/*
 * main.c — first C code after crt0.S initialises the runtime.
 *
 * Sentinel variables verify crt0.S ran both loops:
 *   g_data_test  — non-zero init → goes in .data (LMA in Flash, VMA in SRAM)
 *                  crt0 copy loop must copy it from Flash → SRAM before main runs
 *   g_bss_test   — zero init → goes in .bss (only exists in SRAM)
 *                  crt0 zero loop must zero this before main runs
 *
 * volatile: prevents -O2 from eliding reads. Also keeps the sections alive
 * through --gc-sections (the linker sees reads in main → section is reachable).
 *
 * Expected QEMU output:
 *   Hello from RV32!
 *   g_data_test = 0xabcd1234   ← proves .data copy loop worked
 *   g_bss_test  = 0x00000000   ← proves .bss zero loop worked
 *
 * UART: NS16550A at 0x10000000 (QEMU virt machine).
 *   THR offset 0 = transmit holding register (write byte to send)
 *   LSR offset 5 bit 5 (THRE) = 1 when transmitter ready for next byte
 * QEMU pre-initialises baud rate — no divisor latch setup needed.
 * Reference: NS16550A datasheet Table 1 "Register Map"
 *            QEMU source: hw/riscv/virt.c, VIRT_UART0 = 0x10000000
 */

#define UART_BASE  0x10000000UL
#define UART_THR   (*(volatile unsigned char *)(UART_BASE + 0))
#define UART_LSR   (*(volatile unsigned char *)(UART_BASE + 5))
#define UART_THRE  (1u << 5)

volatile int g_data_test = 0xABCD1234;
volatile int g_bss_test;

/* declared in clint.c — written by timer_isr, read here */
extern volatile unsigned int g_ticks;

static void uart_putc(char c)
{
    while (!(UART_LSR & UART_THRE)) {}
    UART_THR = (unsigned char)c;
}

static void uart_puts(const char *s)
{
    while (*s)
        uart_putc(*s++);
}


/* declared in clint.c */
void clint_init(void);

static void uart_print_dec(unsigned int v)
{
    char buf[10];
    int  i = 0;
    if (v == 0) { uart_putc('0'); return; }
    while (v) { buf[i++] = '0' + (v % 10); v /= 10; }
    while (i--) uart_putc(buf[i]);
}

int main(void)
{
    uart_puts("Hello from RV32!\r\n");

    /* arm the CLINT timer */
    clint_init();

    /* enable machine timer interrupt in mie (bit 7 = MTIE)
       csrsi only takes a 5-bit immediate — use csrrs with a register instead */
    unsigned int mtie = (1u << 7);
    __asm__ volatile ("csrrs zero, mie, %0" : : "r"(mtie));

    unsigned int last_tick = 0;
    while (1) {
        unsigned int t = g_ticks;          /* one volatile read */
        if (t != last_tick) {
            last_tick = t;
            uart_puts("tick ");
            uart_print_dec(t);
            uart_puts("\r\n");
        }
    }

    return 0;
}
