# rv32-bare-metal — Project Context for Claude

## What This Is
Bare-metal RISC-V firmware on QEMU virt machine (RV32IMAC).
Resume project targeting Qualcomm, TI, NXP, Bosch.
No HAL, no vendor library, no RTOS, no stdlib.

## Developer Background
- 6 months production STM32 (ARM Cortex-M) and ESP32 experience
- Learning RISC-V ISA and bare-metal from scratch
- Wants explanation of concepts + sources, not just code

## Ground Rules Claude Must Follow
1. Before every file or concept — explain it simply, then give the code
2. After every non-trivial decision — state exactly where the developer
   would have found that information without Claude (specific doc, section)
3. Goal is to learn deeply, not just get it working
4. Speed matters — no unnecessary padding

## Toolchain
- OS: Ubuntu 24.04
- GCC: riscv64-unknown-elf-gcc 13.2.0  (needs _zicsr suffix)
- QEMU: qemu-system-riscv32 8.2.2
- GDB: gdb-multiarch 15.1
- binutils: 2.42

## Hardware Target
QEMU virt machine (not real hardware yet)
Real target when available: Sipeed Longan Nano (GD32VF103, RV32IMAC)
Porting from QEMU to hardware = 4 address changes in linker script

## QEMU virt Memory Map
0x80000000  DRAM (QEMU virt ROM jumps here — code must live here)
0x10000000  UART NS16550A
0x02000000  CLINT
0x0C000000  PLIC

NOTE: 0x20000000 is wrong for QEMU virt. Learned via GDB debugging session.
      QEMU's internal ROM at 0x1000 does `jr t0` where t0=0x80000000 always.

## Linker Script Layout
FLASH (rx)  : 0x80000000  64KB  (code lives here)
SRAM  (rwx) : 0x80010000  64KB  (stack, data, bss here)

## Week 1 Progress (update this as days complete)
- [x] Day 1: Toolchain installed and verified
- [x] Day 1: Repo structure created
- [x] Day 1: Makefile written and understood
- [x] Day 1: Linker script written and understood
- [x] Day 1: crt0.S — complete and understood
- [x] Day 1: First successful build with non-zero .text
- [x] Day 1: GDB confirms g_data_test=0xabcd1234 and g_bss_test=0x0 on QEMU
- [x] Day 1: Debugged boot failure with GDB (wrong DRAM base: 0x20000000 → 0x80000000)
- [x] Day 2: vectors.S — interrupt vector table, trap frame, Vectored mtvec
- [x] Day 3: CLINT timer interrupt (mtime, mtimecmp, RVC compressed j bug)
- [ ] Day 4: Improved fault handler — read mcause/mepc over UART
- [ ] Day 5: UART driver as a proper module (tx, rx, interrupt-driven)
- [ ] Day 6: GPIO equivalent — memory-mapped peripheral from scratch
- [ ] Day 7: Bring-up on real hardware (Sipeed Longan Nano, GD32VF103)

## Current Status
Day 1 complete. Firmware boots on QEMU, UART output verified.
Next: vectors.S — interrupt vector table and Vectored mode mtvec.

## Files Written So Far
- Makefile             — complete, understood
- linker/rv32-virt.ld  — complete, understood (fixed ORIGIN to 0x80000000)
- startup/crt0.S       — complete, understood, verified on QEMU
- startup/vectors.S    — empty stub, Day 2
- app/main.c           — sentinel variables + UART driver, verified
- app/fault_handler.c  — stub, improved in Day 4

## Key Concepts Covered
- Cross-toolchain: what each tool does, why -nostdlib -nostartfiles
- Linker script: MEMORY block, SECTIONS, VMA vs LMA, exported symbols
- Why .data has two addresses and what bridges the gap (crt0.S copy loop)
- mtvec: trap vector register, Direct vs Vectored mode
- RISC-V vs ARM differences: no automatic register save on trap,
  CSR instructions not memory-mapped, x0 always zero
- volatile: prevents optimizer caching values written by assembly/ISR
- la pseudo-instruction: expands to auipc+addi, PC-relative, position-independent
- GDB remote debugging: qemu -S -gdb tcp::3333, target remote :3333
- QEMU virt boot sequence: ROM at 0x1000 → jr to 0x80000000