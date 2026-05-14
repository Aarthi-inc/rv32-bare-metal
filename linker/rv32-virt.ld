/* ─────────────────────────────────────────────────────────────────────────────
   rv32-virt.ld — Linker script for QEMU virt machine (RV32IMAC)

   QEMU virt machine memory map (what the hardware gives us):
     0x20000000  128MB  DRAM
     0x10000000  —      UART NS16550A
     0x02000000  —      CLINT
     0x0C000000  —      PLIC

   We split the first 128KB of DRAM into two logical regions to mirror
   a real embedded chip's Flash/SRAM split:
     FLASH : 0x20000000  64KB  (code + rodata + .data image)  read/execute
     SRAM  : 0x20010000  64KB  (stack + .data + .bss)         read/write

   On real GD32VF103 hardware, only the ORIGIN addresses change:
     FLASH : 0x08000000  128KB
     SRAM  : 0x20000000  32KB
   ───────────────────────────────────────────────────────────────────────────── */

OUTPUT_ARCH(riscv)      /* tells objdump and GDB this is a RISC-V binary     */
ENTRY(_start)           /* _start in crt0.S is the entry point               */

/* ── Physical memory regions ────────────────────────────────────────────────
   These must match what the hardware (or QEMU) actually provides.
   (rx)  = readable, executable — Flash attributes
   (rwx) = readable, writable, executable — SRAM attributes
   The linker warns if you try to place a section in a region whose
   attributes do not match the section's required attributes.           */

MEMORY
{
    FLASH (rx)  : ORIGIN = 0x80000000, LENGTH = 64K
    SRAM  (rwx) : ORIGIN = 0x80010000, LENGTH = 64K
}

/* Stack size — 8KB. Enough for several levels of nested calls.
   Increase this if you add deep recursion or large stack frames.      */
_stack_size = 0x2000;

/* ── Output sections ─────────────────────────────────────────────────────── */
SECTIONS
{
    /* ── .text : executable code ───────────────────────────────────────────
       KEEP(.text.init) ensures crt0.S is placed FIRST, regardless of
       --gc-sections removing unused sections. The CPU fetches from
       ORIGIN(FLASH) on reset — crt0.S must be there.                  */
    .text : {
        KEEP(*(.text.init))         /* crt0.S: must be at 0x20000000    */
        *(.text .text.*)            /* all other code                    */
        *(.rodata .rodata.*)        /* read-only data: string literals,
                                       const arrays, lookup tables       */
        . = ALIGN(4);              /* align to 4-byte boundary          */
    } > FLASH

    /* ── .data : initialised global and static variables ───────────────────
       "> SRAM AT > FLASH" = VMA (runtime address) in SRAM,
                             LMA (stored image) placed right after .text
                             in FLASH automatically by the linker.
       This avoids a circular reference: AT(_sidata) before .data is placed
       would cause the linker to resolve _sidata = 0.
       _sidata is assigned via LOADADDR() AFTER placement, when the value
       is known.
       Reference: GNU ld manual, "Output Section LMA", AT> syntax.      */
    .data : {
        _sdata = .;                 /* VMA start — copy destination      */
        *(.data .data.*)
        *(.sdata .sdata.*)          /* small data (GP-relative, RISC-V)  */
        . = ALIGN(4);
        _edata = .;                 /* VMA end — stop copying here       */
    } > SRAM AT > FLASH

    /* Assigned after .data is placed so LOADADDR() returns the correct
       Flash address. crt0.S copy loop reads from _sidata as source.    */
    _sidata = LOADADDR(.data);

    /* ── .bss : zero-initialised globals and statics ───────────────────────
       .bss has no LMA — there is nothing to store in Flash because the
       values are always zero. crt0.S writes zeros from _sbss to _ebss.
       C standard guarantees all globals without explicit initialisers
       are zero — your startup code is what makes that guarantee true.  */
    .bss : {
        . = ALIGN(4);
        _sbss = .;
        *(.bss .bss.*)
        *(.sbss .sbss.*)
        *(COMMON)                   /* unresolved tentative definitions  */
        . = ALIGN(4);
        _ebss = .;
    } > SRAM

    /* ── .stack : grows downward from _estack ──────────────────────────────
       We place the stack above .bss. The stack grows downward in RISC-V
       (and in almost all architectures). _estack is the TOP of the stack
       — the initial value of sp in crt0.S.
       _sstack is the BOTTOM — used for stack overflow canary later.    */
    .stack (NOLOAD) : {
        . = ALIGN(8);              /* 8-byte align for ABI compliance   */
        _sstack = .;               /* bottom of stack                   */
        . += _stack_size;
        _estack = .;               /* top of stack — set sp here        */
    } > SRAM

    /* ── Discard unwanted sections ─────────────────────────────────────────
       .eh_frame is exception handling tables — not needed bare-metal.
       .note.* is build metadata — wastes Flash space.                  */
    /DISCARD/ : {
        *(.eh_frame)
        *(.note.*)
    }
}