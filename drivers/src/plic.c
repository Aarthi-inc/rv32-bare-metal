/*
 * plic.c — Platform-Level Interrupt Controller driver
 *
 * The PLIC routes external peripheral interrupts to the CPU.
 * All external devices (UART, SPI, GPIO...) signal through it.
 * When any enabled source fires, the CPU sees mcause = 0x8000000B (cause 11).
 * The handler then calls plic_claim() to find out which source fired.
 *
 * QEMU virt PLIC memory map (hart 0, M-mode):
 *   0x0C000000 + 4*src  priority register for source N  (0 = disabled)
 *   0x0C002000          enable bits for sources 0-31
 *   0x0C200000          priority threshold (interrupts below this are masked)
 *   0x0C200004          claim (read) / complete (write)
 *
 * Reference: RISC-V Privileged Spec §10 "PLIC"
 *            QEMU source: hw/riscv/virt.c
 */

#include "plic.h"

#define PLIC_BASE                  0x0C000000UL
#define PLIC_PRIORITY(src)         (*(volatile unsigned int *)(PLIC_BASE + 4*(src)))
#define PLIC_ENABLE                (*(volatile unsigned int *)(PLIC_BASE + 0x2000))
#define PLIC_THRESHOLD             (*(volatile unsigned int *)(PLIC_BASE + 0x200000))
#define PLIC_CLAIM_COMPLETE        (*(volatile unsigned int *)(PLIC_BASE + 0x200004))

void plic_init(void)
{
    /* priority 1 = minimum, but above threshold of 0 — interrupt will fire */
    PLIC_PRIORITY(PLIC_SOURCE_UART) = 1;

    /* enable bit 10 (UART) in the M-mode enable register for hart 0 */
    PLIC_ENABLE |= (1u << PLIC_SOURCE_UART);

    /* threshold 0 = accept all sources with priority >= 1 */
    PLIC_THRESHOLD = 0;
}

/* plic_claim — read which source fired. Must be called at start of handler.
   The PLIC stops signalling the interrupt until complete() is called.   */
unsigned int plic_claim(void)
{
    return PLIC_CLAIM_COMPLETE;
}

/* plic_complete — tell PLIC the interrupt is handled.
   Write the source ID back to the same claim/complete register.         */
void plic_complete(unsigned int source)
{
    PLIC_CLAIM_COMPLETE = source;
}
