# rv32-bare-metal — Project Notes

## What This Is
Bare-metal RISC-V firmware running on QEMU virt machine (RV32IMAC).
No HAL, no vendor library, no RTOS, no stdlib — everything built from scratch.

## Toolchain
- OS: Ubuntu 24.04
- GCC: riscv64-unknown-elf-gcc 13.2.0 (needs `_zicsr` suffix for CSR instructions)
- QEMU: qemu-system-riscv32 8.2.2
- GDB: gdb-multiarch 15.1
- binutils: 2.42

## Hardware Target
QEMU `virt` machine. Real target when available: Sipeed Longan Nano (GD32VF103, RV32IMAC).
Porting from QEMU to hardware requires changing 4 addresses in the linker script.

## QEMU virt Memory Map
```
0x80000000  DRAM  — code must live here (QEMU ROM jumps to this address)
0x10000000  UART  — NS16550A
0x02000000  CLINT — Core Local Interruptor (mtime, mtimecmp)
0x0C000000  PLIC  — Platform Level Interrupt Controller
```

**Note:** `0x20000000` is wrong for QEMU virt. QEMU's internal ROM at `0x1000` executes
`jr t0` with `t0 = 0x80000000` unconditionally. Verified via GDB.

## Linker Script Layout
```
FLASH (rx)  : ORIGIN = 0x80000000,  LENGTH = 64K   ← code
SRAM  (rwx) : ORIGIN = 0x80010000,  LENGTH = 64K   ← stack, .data, .bss
```

## Project Directory Structure
```
startup/          crt0.S, vectors.S  — hardware init and trap vectors
drivers/
  include/        driver public headers (uart.h, timer.h, plic.h, ...)
  src/            driver source files  (uart.c, timer.c, plic.c, ...)
lib/              portable utility code (cobs, ring_buffer, iir_filter)
app/              application code (main.c, fault_handler.c, ...)
linker/           linker script
build/            generated objects and ELF (not committed)
docs/             architecture notes
host/             host-side tooling (Python)
toolchain/        GDB config
```

## Progress Checklist

### Toolchain and build system
- [x] Cross-toolchain installed and verified
- [x] Makefile with automatic source discovery
- [x] Linker script with correct QEMU virt addresses

### Startup and boot
- [x] `crt0.S` — stack init, `.data` copy loop, `.bss` zero loop, mtvec, call main
- [x] First successful build; GDB confirms `g_data_test=0xabcd1234`, `g_bss_test=0x0`
- [x] Debugged boot failure (wrong DRAM base `0x20000000` → `0x80000000`)

### Interrupt infrastructure
- [x] `vectors.S` — Vectored mtvec, trap frame (31 GPRs + mepc), `mret`
- [x] Fixed RVC compressed instruction bug in vector table (`.option norvc`)
- [x] CLINT timer interrupt — mtime, mtimecmp, re-arm in ISR, 30 s tick

### Drivers
- [x] Fault handler — reads `mcause`/`mepc`, prints over UART
- [x] UART driver — polled TX, interrupt-driven RX, ring buffer, PLIC integration

### Pending
- [ ] GPIO / memory-mapped peripheral from scratch
- [ ] Port to real hardware (GD32VF103)

## Key Concepts

| Concept | What it means |
|---------|---------------|
| `mtvec` | Trap vector register — Direct vs Vectored mode |
| `.option norvc` | Disables RVC compressed instructions; required so each vector entry is exactly 4 bytes |
| `mtime` / `mtimecmp` | 64-bit CLINT registers; ISR re-arms by adding INTERVAL to mtimecmp |
| Safe 64-bit read | Read hi → lo → hi; retry if hi changed (prevents stale high word on overflow) |
| `mret` | Restores `pc = mepc`, `MIE = MPIE`; ARM equivalent is `bx lr` from an ISR |
| PLIC claim/complete | Read claim register to get source ID; write same register to signal done |
| Ring buffer | Head written by ISR, tail read by main; both indices are `volatile` |
| `volatile` | Prevents the optimizer from caching a value that can change outside normal control flow |
| `la` pseudo-instruction | Expands to `auipc + addi` — PC-relative, position-independent |
