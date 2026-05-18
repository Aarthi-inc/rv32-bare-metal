/*
 * timer.c — CLINT timer driver (Core Local INTerruptor)
 *
 * The CLINT provides two memory-mapped registers:
 *   mtime     — 64-bit free-running counter, increments at 10 MHz on QEMU virt
 *   mtimecmp  — 64-bit compare: when mtime >= mtimecmp, timer interrupt fires
 *
 * To get a periodic interrupt:
 *   1. Set mtimecmp = mtime + INTERVAL  (arm)
 *   2. Enable MTIE in mie register
 *   3. In the ISR: mtimecmp += INTERVAL  (re-arm)
 *
 * Reference: RISC-V Privileged Spec §3.2.1 "Machine Timer Registers"
 *            QEMU source: hw/riscv/virt.c  VIRT_CLINT = 0x02000000
 */

#include "timer.h"

#define CLINT_BASE   0x02000000UL
#define MTIMECMP_LO  (*(volatile unsigned int *)(CLINT_BASE + 0x4000))
#define MTIMECMP_HI  (*(volatile unsigned int *)(CLINT_BASE + 0x4004))
#define MTIME_LO     (*(volatile unsigned int *)(CLINT_BASE + 0xbff8))
#define MTIME_HI     (*(volatile unsigned int *)(CLINT_BASE + 0xbffc))

/* 10 MHz clock → 300,000,000 ticks = 30 second interval */
#define TIMER_INTERVAL  300000000UL

/* Shared with main() — must be volatile: written by ISR, read by main */
volatile unsigned int g_ticks = 0;

/*
 * Read mtime safely on a 32-bit CPU.
 * Problem: mtime is 64-bit, we read it in two 32-bit halves.
 * If the low word overflows between the two reads, the high word is stale.
 * Fix: read hi → lo → hi again. If hi changed, retry.
 */
static unsigned long long mtime_read(void)
{
    unsigned int hi, lo;
    do {
        hi = MTIME_HI;
        lo = MTIME_LO;
    } while (MTIME_HI != hi);
    return ((unsigned long long)hi << 32) | lo;
}

void clint_init(void)
{
    unsigned long long now = mtime_read();
    unsigned long long cmp = now + TIMER_INTERVAL;
    MTIMECMP_HI = (unsigned int)(cmp >> 32);
    MTIMECMP_LO = (unsigned int)(cmp & 0xFFFFFFFFUL);
}

void timer_isr(void)
{
    unsigned long long cmp;
    cmp  = (unsigned long long)MTIMECMP_HI << 32;
    cmp |= MTIMECMP_LO;
    cmp += TIMER_INTERVAL;
    MTIMECMP_HI = (unsigned int)(cmp >> 32);
    MTIMECMP_LO = (unsigned int)(cmp & 0xFFFFFFFFUL);
    g_ticks++;
}
