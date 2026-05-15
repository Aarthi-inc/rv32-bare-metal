/*
 * trap_handler — machine-mode trap entry point.
 *
 * mtvec is set to this address in crt0.S (Direct mode, LSBs = 00).
 * The CPU arrives here on ANY trap: illegal instruction, load fault,
 * misaligned access, environment call (ecall), or any interrupt.
 *
 * RISC-V does NOT save registers automatically (unlike ARM Cortex-M).
 * The CPU only saves:
 *   mepc   — address of the instruction that caused the trap
 *   mcause — reason code (bit 31 = interrupt, bits 30:0 = code)
 *   mtval  — faulting address (for load/store faults) or 0
 *
 * We spin here. Week 2: read mcause and print a diagnostic over UART.
 *
 * Reference: RISC-V Privileged Spec §3.1.15 "mcause", §3.1.16 "mepc"
 */
/* frame[0] = mepc, frame[1] = ra, frame[5] = t0, frame[10] = a0, etc.
   Day 4: read mcause CSR here and print a diagnostic over UART.      */
void trap_handler_c(unsigned int *frame)
{
    (void)frame;
    while (1) {}
}
