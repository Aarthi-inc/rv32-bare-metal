/*
 * clint.c — CLINT timer driver (Core Local INTerruptor)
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

#define CLINT_BASE      0x02000000UL
#define MTIMECMP_LO  (*(volatile unsigned int *)(CLINT_BASE + 0x4000))
#define MTIMECMP_HI  (*(volatile unsigned int *)(CLINT_BASE + 0x4004))
#define MTIME_LO     (*(volatile unsigned int *)(CLINT_BASE + 0xbff8))
#define MTIME_HI     (*(volatile unsigned int *)(CLINT_BASE + 0xbffc))

/* 10 MHz clock → 1,000,000 ticks = 100 ms interval */
#define TIMER_INTERVAL  1000000UL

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

/*
 * clint_init — arm the timer for the first tick.
 * Call once from main() before enabling MTIE in mie.
 */
void clint_init(void)
{
    unsigned long long now = mtime_read();
    unsigned long long cmp = now + TIMER_INTERVAL;
    /* write high word first, then low — prevents a spurious early fire */
    MTIMECMP_HI = (unsigned int)(cmp >> 32);
    MTIMECMP_LO = (unsigned int)(cmp & 0xFFFFFFFFUL);
}

/*
 * timer_isr — called from machine_timer_entry in vectors.S.
 * Re-arms mtimecmp and increments the tick counter.
 */
void timer_isr(void)
{
    unsigned long long cmp;

    /* re-arm: advance mtimecmp by one interval */
    cmp  = (unsigned long long)MTIMECMP_HI << 32;
    cmp |= MTIMECMP_LO;
    cmp += TIMER_INTERVAL;
    MTIMECMP_HI = (unsigned int)(cmp >> 32);
    MTIMECMP_LO = (unsigned int)(cmp & 0xFFFFFFFFUL);

    g_ticks++;
}
