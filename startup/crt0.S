/* ─────────────────────────────────────────────────────────────────────────────
   crt0.S — C Runtime Zero: bare-metal RISC-V startup code
   
   This is the first code the CPU executes after reset. No vendor library,
   no OS, nothing runs before this file.

   The CPU fetches its first instruction from ORIGIN(FLASH) = 0x20000000.
   The linker script places .text.init first, so _start lands there.

   Reference: RISC-V Privileged Architecture Spec, Chapter 3 (Machine ISA)
              RISC-V ABI Specification (register conventions)
   ───────────────────────────────────────────────────────────────────────────── */

/* ── Section declaration ──────────────────────────────────────────────────────
   "ax" = allocatable (takes space in binary) + executable
   This section name matches KEEP(*(.text.init)) in the linker script.
   Without KEEP, --gc-sections could remove it as "unreferenced".           */
    .section .text.init, "ax"
    .global  _start
    .type    _start, @function

_start:

/* ── Step 1: Initialise the stack pointer ────────────────────────────────────
   sp (x2) must be set before any function call or any C code runs.
   _estack is the linker symbol at the TOP of the .stack section in SRAM.
   The stack grows downward: first push decrements sp by 4, then writes.
   
   la is a pseudo-instruction: the assembler expands it to AUIPC + ADDI,
   which loads a PC-relative address. This works regardless of where
   the code is loaded in memory — it is position-independent.              */
    la      sp, _estack

/* ── Step 2: Copy .data from Flash (LMA) to SRAM (VMA) ──────────────────────
   Initialised globals (e.g. int x = 5;) have their initial values stored
   in Flash as part of the binary image (at the LMA). At runtime, the CPU
   reads/writes them from SRAM (the VMA). We bridge this gap here.
   
   _sidata = start of .data image in Flash  (LMA, source)
   _sdata  = start of .data region in SRAM  (VMA, destination)
   _edata  = end   of .data region in SRAM  (VMA, stop condition)
   
   All three are symbols exported by the linker script.                    */
    la      t0, _sidata         /* source: .data image in Flash             */
    la      t1, _sdata          /* destination: .data in SRAM               */
    la      t2, _edata          /* end of destination                       */

.copy_data:
    bgeu    t1, t2, .zero_bss   /* if dest_ptr >= end, copy is done         */
    lw      t3, 0(t0)           /* load 4 bytes from Flash                  */
    sw      t3, 0(t1)           /* store 4 bytes to SRAM                    */
    addi    t0, t0, 4           /* advance source pointer by 4 bytes        */
    addi    t1, t1, 4           /* advance destination pointer by 4 bytes   */
    j       .copy_data          /* loop                                     */

/* ── Step 3: Zero the .bss section ──────────────────────────────────────────
   Zero-initialised globals (e.g. int x; or int x = 0;) are in .bss.
   The C standard guarantees they are zero at program start. There is no
   Flash image for .bss (nothing to store — it is all zeros). We zero it
   here so that guarantee holds.
   
   _sbss = start of .bss in SRAM
   _ebss = end   of .bss in SRAM                                           */
.zero_bss:
    la      t0, _sbss
    la      t1, _ebss

.zero_bss_loop:
    bgeu    t0, t1, .setup_trap  /* if ptr >= end, done                     */
    sw      zero, 0(t0)          /* store 32-bit zero (x0 is always zero)   */
    addi    t0, t0, 4
    j       .zero_bss_loop

/* ── Step 4: Configure mtvec — the trap vector register ─────────────────────
   mtvec holds the address the CPU jumps to on ANY trap (exception or
   interrupt). If mtvec is not set and a trap occurs, the CPU jumps to
   address 0 — which is either aliased to our code or undefined behaviour.
   
   We set it to our C trap handler address before enabling anything.
   
   mtvec low 2 bits = MODE:
     00 = Direct: all traps jump to BASE (mtvec & ~3)
     01 = Vectored: exceptions go to BASE, interrupts go to BASE + 4*cause
   
   We use Direct mode (MODE=00). The handler inspects mcause to determine
   what happened. Vectored mode is configured in Week 2 for performance.
   
   Reference: RISC-V Privileged Spec, Section 3.1.7 "mtvec"               */
.setup_trap:
    la      t0, _vector_table    /* base address of the vector table        */
    ori     t0, t0, 1            /* set MODE bit 0 = 1 → Vectored mode      */
    csrw    mtvec, t0            /* write BASE|1 to mtvec                   */

/* ── Step 5: Enable machine-level interrupts in mstatus ─────────────────────
   mstatus.MIE (bit 3) is the global machine interrupt enable.
   Setting it to 1 allows interrupts to be taken.
   Individual interrupt sources are still controlled by mie register.
   
   We set it now so the trap handler can fire if something goes wrong
   during initialisation in main().
   
   li is a pseudo-instruction: Load Immediate.
   csrrs = CSR Read-Set: atomically reads CSR then ORs in the bits.
   
   Reference: RISC-V Privileged Spec, Section 3.1.6 "mstatus"             */
    li      t0, (1 << 3)        /* MIE is bit 3 of mstatus                 */
    csrrs   zero, mstatus, t0   /* set MIE bit, discard old value           */

/* ── Step 6: Call main() ─────────────────────────────────────────────────── */
    call    main

/* ── Step 7: Infinite loop if main() returns ─────────────────────────────── */
/* main() should never return in bare-metal firmware. If it does, something   */
/* is badly wrong. We halt the core with wfi (Wait For Interrupt) rather      */
/* than letting the PC run off into undefined memory.                          */
.hang:
    wfi
    j       .hang

    .size _start, . - _start