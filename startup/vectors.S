/* ─────────────────────────────────────────────────────────────────────────────
   vectors.S — Machine-mode trap vector table and trap entry stub

   Vectored mode: mtvec = BASE | 0x1
     Exception        → BASE + 0        (all exceptions use entry 0)
     Interrupt cause N → BASE + 4×N     (each interrupt gets its own entry)

   Reference: RISC-V Privileged Spec §3.1.7 "mtvec", Table 3.6 "mcause values"
   ───────────────────────────────────────────────────────────────────────────── */

/* ── Trap frame layout ────────────────────────────────────────────────────────
   128 bytes (32 slots × 4 bytes) allocated on the stack before any C code.

   We index by register number (offset = reg_num × 4) so the layout is
   easy to read in GDB: frame[1] = ra, frame[5] = t0, frame[10] = a0, etc.
   Slot 0 is repurposed for mepc — x0 is hardwired zero, never needs saving.

     offset   0:  mepc  (address of the interrupted instruction)
     offset   4:  x1    ra
     offset   8:  x2    sp  (original sp = current sp + FRAME_SIZE)
     offset  12:  x3    gp
     offset  16:  x4    tp
     offset  20:  x5    t0
     offset  24:  x6    t1
     offset  28:  x7    t2
     offset  32:  x8    s0 / fp
     offset  36:  x9    s1
     offset  40:  x10   a0
     offset  44:  x11   a1
     offset  48:  x12   a2
     offset  52:  x13   a3
     offset  56:  x14   a4
     offset  60:  x15   a5
     offset  64:  x16   a6
     offset  68:  x17   a7
     offset  72:  x18   s2
     offset  76:  x19   s3
     offset  80:  x20   s4
     offset  84:  x21   s5
     offset  88:  x22   s6
     offset  92:  x23   s7
     offset  96:  x24   s8
     offset 100:  x25   s9
     offset 104:  x26   s10
     offset 108:  x27   s11
     offset 112:  x28   t3
     offset 116:  x29   t4
     offset 120:  x30   t5
     offset 124:  x31   t6                                                    */

#define FRAME_SIZE  128

/* ── Vector table ─────────────────────────────────────────────────────────────
   .balign 64: forces 64-byte alignment.
   RISC-V Privileged Spec §3.1.7: BASE for Vectored mode must be
   64-byte aligned so the hardware masking of mtvec[5:0] works correctly.

   Each entry is one 4-byte `j` instruction (J-type, ±1MB range).
   All entries point to trap_entry for now.
   Day 3 gives entry 7 its own timer handler.                             */

    .section .text.vectors, "ax"
    .balign 64
    .global _vector_table

/* .option norvc: disable Compressed (RVC) instructions for this table.
   The C extension lets the assembler encode `j` as a 2-byte c.j to save
   space — normally good, but the vector table requires exactly 4 bytes per
   entry because the CPU computes BASE + 4×cause to find each handler.
   A 2-byte j makes every entry land at the wrong address.
   Reference: RISC-V ISA Spec §27 "RVC", GNU as manual ".option" directive */
    .option norvc
_vector_table:
    j    trap_entry          /*  0: all synchronous exceptions               */
    j    trap_entry          /*  1: supervisor software interrupt            */
    j    trap_entry          /*  2: (reserved)                               */
    j    trap_entry          /*  3: machine software interrupt               */
    j    trap_entry          /*  4: (reserved)                               */
    j    trap_entry          /*  5: supervisor timer interrupt               */
    j    trap_entry          /*  6: (reserved)                               */
    j    machine_timer_entry  /*  7: machine timer interrupt  (CLINT)         */
    j    trap_entry          /*  8: (reserved)                               */
    j    trap_entry          /*  9: supervisor external interrupt            */
    j    trap_entry          /* 10: (reserved)                               */
    j    machine_ext_entry   /* 11: machine external interrupt (PLIC)        */
    .option rvc

/* ── trap_entry: save registers → call C → restore registers → mret ──────────
   Why assembly and not C directly?
   A trap can fire at ANY instruction in main(). The C ABI does not save
   caller-saved registers (t0-t6, a0-a7, ra) across calls. If we jumped
   directly into a C handler, it would overwrite those registers and the
   interrupted code would resume with corrupted values.

   We save ALL 31 general-purpose registers (x1-x31) plus mepc before
   touching any register with C code.

   Saving original sp (x2) requires one trick: after `addi sp, sp, -128`
   only sp has changed. We borrow ra (already saved to the frame) to
   compute original_sp = sp + FRAME_SIZE, save it, then reload ra.        */

    .global trap_entry
    .type   trap_entry, @function
trap_entry:

    /* ── Allocate trap frame ───────────────────────────────────────────────
       Only sp changes. Every other register still holds its pre-trap value. */
    addi sp, sp, -FRAME_SIZE

    /* ── Save ra first, borrow it to record original sp ───────────────────
       t0 also holds a pre-trap value we must not overwrite before saving.
       ra is the safest scratch: save it, use it, restore it.            */
    sw   ra,  4(sp)              /* save ra                                  */
    addi ra, sp, FRAME_SIZE      /* ra = original sp (before allocation)     */
    sw   ra,  8(sp)              /* save original sp in frame slot 2         */
    lw   ra,  4(sp)              /* restore ra — now ra is correct again     */

    /* ── Save remaining GPRs ──────────────────────────────────────────────
       All are still their original pre-trap values at this point.        */
    sw   x3,   12(sp)            /* gp  */
    sw   x4,   16(sp)            /* tp  */
    sw   x5,   20(sp)            /* t0  */
    sw   x6,   24(sp)            /* t1  */
    sw   x7,   28(sp)            /* t2  */
    sw   x8,   32(sp)            /* s0  */
    sw   x9,   36(sp)            /* s1  */
    sw   x10,  40(sp)            /* a0  */
    sw   x11,  44(sp)            /* a1  */
    sw   x12,  48(sp)            /* a2  */
    sw   x13,  52(sp)            /* a3  */
    sw   x14,  56(sp)            /* a4  */
    sw   x15,  60(sp)            /* a5  */
    sw   x16,  64(sp)            /* a6  */
    sw   x17,  68(sp)            /* a7  */
    sw   x18,  72(sp)            /* s2  */
    sw   x19,  76(sp)            /* s3  */
    sw   x20,  80(sp)            /* s4  */
    sw   x21,  84(sp)            /* s5  */
    sw   x22,  88(sp)            /* s6  */
    sw   x23,  92(sp)            /* s7  */
    sw   x24,  96(sp)            /* s8  */
    sw   x25, 100(sp)            /* s9  */
    sw   x26, 104(sp)            /* s10 */
    sw   x27, 108(sp)            /* s11 */
    sw   x28, 112(sp)            /* t3  */
    sw   x29, 116(sp)            /* t4  */
    sw   x30, 120(sp)            /* t5  */
    sw   x31, 124(sp)            /* t6  */

    /* ── Save mepc ────────────────────────────────────────────────────────
       mepc = address of the instruction that caused the trap.
       Store it in frame slot 0 (x0 slot — x0 is always 0, never saved). */
    csrr t0, mepc
    sw   t0, 0(sp)

    /* ── Call C handler ───────────────────────────────────────────────────
       a0 = pointer to trap frame. C handler can read mcause/mepc from CSRs
       and optionally advance mepc (frame[0] += 4) to skip a bad instruction. */
    mv   a0, sp
    call trap_handler_c

    /* ── Restore mepc ─────────────────────────────────────────────────────
       Read back from frame in case C handler modified it.              */
    lw   t0, 0(sp)
    csrw mepc, t0

    /* ── Restore all GPRs ─────────────────────────────────────────────── */
    lw   x1,   4(sp)
    /* x2 (sp) restored last */
    lw   x3,   12(sp)
    lw   x4,   16(sp)
    lw   x5,   20(sp)
    lw   x6,   24(sp)
    lw   x7,   28(sp)
    lw   x8,   32(sp)
    lw   x9,   36(sp)
    lw   x10,  40(sp)
    lw   x11,  44(sp)
    lw   x12,  48(sp)
    lw   x13,  52(sp)
    lw   x14,  56(sp)
    lw   x15,  60(sp)
    lw   x16,  64(sp)
    lw   x17,  68(sp)
    lw   x18,  72(sp)
    lw   x19,  76(sp)
    lw   x20,  80(sp)
    lw   x21,  84(sp)
    lw   x22,  88(sp)
    lw   x23,  92(sp)
    lw   x24,  96(sp)
    lw   x25, 100(sp)
    lw   x26, 104(sp)
    lw   x27, 108(sp)
    lw   x28, 112(sp)
    lw   x29, 116(sp)
    lw   x30, 120(sp)
    lw   x31, 124(sp)

    /* ── Restore sp and return from trap ──────────────────────────────────
       mret atomically:
         pc      ← mepc  (resume interrupted code)
         MIE     ← MPIE  (restore interrupt enable)
         privilege ← MPP (restore privilege level)
       Never use `ret` here — it only jumps to ra, it does not restore
       mstatus or privilege.                                             */
    addi sp, sp, FRAME_SIZE
    mret

    .size trap_entry, . - trap_entry

/* ── machine_timer_entry: same save/restore as trap_entry, calls timer_isr ──
   Separate entry so the timer gets its own C handler without going through
   the generic trap dispatcher. Day 3 onwards this is the CLINT tick path.  */

    .global machine_timer_entry
    .type   machine_timer_entry, @function
machine_timer_entry:
    addi sp, sp, -FRAME_SIZE

    sw   ra,  4(sp)
    addi ra, sp, FRAME_SIZE
    sw   ra,  8(sp)
    lw   ra,  4(sp)

    sw   x3,   12(sp)
    sw   x4,   16(sp)
    sw   x5,   20(sp)
    sw   x6,   24(sp)
    sw   x7,   28(sp)
    sw   x8,   32(sp)
    sw   x9,   36(sp)
    sw   x10,  40(sp)
    sw   x11,  44(sp)
    sw   x12,  48(sp)
    sw   x13,  52(sp)
    sw   x14,  56(sp)
    sw   x15,  60(sp)
    sw   x16,  64(sp)
    sw   x17,  68(sp)
    sw   x18,  72(sp)
    sw   x19,  76(sp)
    sw   x20,  80(sp)
    sw   x21,  84(sp)
    sw   x22,  88(sp)
    sw   x23,  92(sp)
    sw   x24,  96(sp)
    sw   x25, 100(sp)
    sw   x26, 104(sp)
    sw   x27, 108(sp)
    sw   x28, 112(sp)
    sw   x29, 116(sp)
    sw   x30, 120(sp)
    sw   x31, 124(sp)

    csrr t0, mepc
    sw   t0, 0(sp)

    call timer_isr              /* no frame pointer needed — timer just re-arms */

    lw   t0, 0(sp)
    csrw mepc, t0

    lw   x1,   4(sp)
    lw   x3,   12(sp)
    lw   x4,   16(sp)
    lw   x5,   20(sp)
    lw   x6,   24(sp)
    lw   x7,   28(sp)
    lw   x8,   32(sp)
    lw   x9,   36(sp)
    lw   x10,  40(sp)
    lw   x11,  44(sp)
    lw   x12,  48(sp)
    lw   x13,  52(sp)
    lw   x14,  56(sp)
    lw   x15,  60(sp)
    lw   x16,  64(sp)
    lw   x17,  68(sp)
    lw   x18,  72(sp)
    lw   x19,  76(sp)
    lw   x20,  80(sp)
    lw   x21,  84(sp)
    lw   x22,  88(sp)
    lw   x23,  92(sp)
    lw   x24,  96(sp)
    lw   x25, 100(sp)
    lw   x26, 104(sp)
    lw   x27, 108(sp)
    lw   x28, 112(sp)
    lw   x29, 116(sp)
    lw   x30, 120(sp)
    lw   x31, 124(sp)

    addi sp, sp, FRAME_SIZE
    mret

    .size machine_timer_entry, . - machine_timer_entry

/* ── machine_ext_entry: external interrupt (PLIC) ───────────────────────────
   Same save/restore frame as machine_timer_entry.
   Calls ext_irq_handler() which claims the PLIC, dispatches, completes. */

    .global machine_ext_entry
    .type   machine_ext_entry, @function
machine_ext_entry:
    addi sp, sp, -FRAME_SIZE

    sw   ra,  4(sp)
    addi ra, sp, FRAME_SIZE
    sw   ra,  8(sp)
    lw   ra,  4(sp)

    sw   x3,   12(sp)
    sw   x4,   16(sp)
    sw   x5,   20(sp)
    sw   x6,   24(sp)
    sw   x7,   28(sp)
    sw   x8,   32(sp)
    sw   x9,   36(sp)
    sw   x10,  40(sp)
    sw   x11,  44(sp)
    sw   x12,  48(sp)
    sw   x13,  52(sp)
    sw   x14,  56(sp)
    sw   x15,  60(sp)
    sw   x16,  64(sp)
    sw   x17,  68(sp)
    sw   x18,  72(sp)
    sw   x19,  76(sp)
    sw   x20,  80(sp)
    sw   x21,  84(sp)
    sw   x22,  88(sp)
    sw   x23,  92(sp)
    sw   x24,  96(sp)
    sw   x25, 100(sp)
    sw   x26, 104(sp)
    sw   x27, 108(sp)
    sw   x28, 112(sp)
    sw   x29, 116(sp)
    sw   x30, 120(sp)
    sw   x31, 124(sp)

    csrr t0, mepc
    sw   t0, 0(sp)

    call ext_irq_handler

    lw   t0, 0(sp)
    csrw mepc, t0

    lw   x1,   4(sp)
    lw   x3,   12(sp)
    lw   x4,   16(sp)
    lw   x5,   20(sp)
    lw   x6,   24(sp)
    lw   x7,   28(sp)
    lw   x8,   32(sp)
    lw   x9,   36(sp)
    lw   x10,  40(sp)
    lw   x11,  44(sp)
    lw   x12,  48(sp)
    lw   x13,  52(sp)
    lw   x14,  56(sp)
    lw   x15,  60(sp)
    lw   x16,  64(sp)
    lw   x17,  68(sp)
    lw   x18,  72(sp)
    lw   x19,  76(sp)
    lw   x20,  80(sp)
    lw   x21,  84(sp)
    lw   x22,  88(sp)
    lw   x23,  92(sp)
    lw   x24,  96(sp)
    lw   x25, 100(sp)
    lw   x26, 104(sp)
    lw   x27, 108(sp)
    lw   x28, 112(sp)
    lw   x29, 116(sp)
    lw   x30, 120(sp)
    lw   x31, 124(sp)

    addi sp, sp, FRAME_SIZE
    mret

    .size machine_ext_entry, . - machine_ext_entry
