/*
 * fault_handler.c — machine-mode exception handler
 *
 * Called from trap_entry in vectors.S on any synchronous exception.
 * Reads mcause and mepc from CSRs, prints a diagnostic, then halts.
 *
 * Reference: RISC-V Privileged Spec §3.1.15 "mcause", §3.1.16 "mepc"
 */

#include "uart.h"

/* mcause exception codes — Privileged Spec Table 3.6 (bit 31 = 0 path) */
static const char *cause_name(unsigned int cause)
{
    switch (cause) {
        case  0: return "instruction address misaligned";
        case  1: return "instruction access fault";
        case  2: return "illegal instruction";
        case  3: return "breakpoint";
        case  4: return "load address misaligned";
        case  5: return "load access fault";
        case  6: return "store address misaligned";
        case  7: return "store access fault";
        case  8: return "environment call (U-mode)";
        case 11: return "environment call (M-mode)";
        default: return "unknown";
    }
}

/*
 * csrr = CSR Read: copies a CSR into a general-purpose register.
 * "=r"(var): output constraint — assembler picks any register, stores result.
 */
void trap_handler_c(unsigned int *frame)
{
    (void)frame;

    unsigned int mcause, mepc;
    __asm__ volatile ("csrr %0, mcause" : "=r"(mcause));
    __asm__ volatile ("csrr %0, mepc"   : "=r"(mepc));

    uart_puts("\r\n*** TRAP ***\r\n");
    uart_puts("mcause = ");
    uart_print_hex(mcause);
    uart_puts("  (");
    uart_puts(mcause & 0x80000000u ? "interrupt" : cause_name(mcause));
    uart_puts(")\r\n");
    uart_puts("mepc   = ");
    uart_print_hex(mepc);
    uart_puts("\r\n");

    while (1) {}
}
