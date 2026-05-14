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

static void uart_print_hex(unsigned int v)
{
    uart_puts("0x");
    for (int i = 7; i >= 0; i--) {
        unsigned int nibble = (v >> (i * 4)) & 0xFu;
        uart_putc(nibble < 10u ? '0' + nibble : 'a' + nibble - 10u);
    }
}

int main(void)
{
    uart_puts("Hello from RV32!\r\n");

    uart_puts(".data Test = ");
    uart_print_hex((unsigned int)g_data_test);
    uart_puts("\r\n");

    uart_puts(".bss Test  = ");
    uart_print_hex((unsigned int)g_bss_test);
    uart_puts("\r\n");

    while (1) {}

    return 0;
}
