# ─────────────────────────────────────────────────────────────────────────────
# rv32-bare-metal | Bare-metal RISC-V on QEMU virt machine
# Toolchain : riscv64-unknown-elf-gcc 13.x (targeting rv32imac)
# QEMU      : qemu-system-riscv32 -machine virt
# ─────────────────────────────────────────────────────────────────────────────

# ── Toolchain prefix ──────────────────────────────────────────────────────────
# All tools are prefixed with this. Change here to switch toolchains.
CROSS   := riscv64-unknown-elf
CC      := $(CROSS)-gcc
AS      := $(CROSS)-gcc        # GCC handles .S files (runs preprocessor first)
LD      := $(CROSS)-gcc        # Use GCC as linker driver, not ld directly
OBJDUMP := $(CROSS)-objdump
OBJCOPY := $(CROSS)-objcopy
SIZE    := $(CROSS)-size

# ── Directories ───────────────────────────────────────────────────────────────
SRC_DIRS := startup drivers/src lib app
BUILD    := build

# ── Source discovery ──────────────────────────────────────────────────────────
# Find all .c and .S files under SRC_DIRS automatically.
# Adding a new source file to the right directory is all that is needed.
C_SRCS  := $(foreach dir,$(SRC_DIRS),$(wildcard $(dir)/*.c))
AS_SRCS := $(foreach dir,$(SRC_DIRS),$(wildcard $(dir)/*.S))

# Build objects mirror the source tree under build/
OBJS    := $(patsubst %.c,$(BUILD)/%.o,$(C_SRCS))
OBJS    += $(patsubst %.S,$(BUILD)/%.o,$(AS_SRCS))

# ── Output names ──────────────────────────────────────────────────────────────
TARGET  := $(BUILD)/rv32-bare-metal
ELF     := $(TARGET).elf
MAP     := $(TARGET).map

# ── Linker script ─────────────────────────────────────────────────────────────
LDSCRIPT := linker/rv32-virt.ld

# ── Architecture flags (shared between compiler and linker) ───────────────────
# rv32imac : 32-bit base + multiply + atomics + compressed
# zicsr    : CSR instructions (required explicit in GCC 13+)
# ilp32    : int/long/ptr = 32-bit, no hardware FPU
# medlow   : code and data assumed within low 2GB (correct for virt machine)
ARCH_FLAGS := \
    -march=rv32imac_zicsr \
    -mabi=ilp32 \
    -mcmodel=medlow

# ── Compiler flags ────────────────────────────────────────────────────────────
CFLAGS := \
    $(ARCH_FLAGS)           \
    -ffreestanding          \
    -ffunction-sections     \
    -fdata-sections         \
    -Wall                   \
    -Wextra                 \
    -g                      \
    -O2                     \
    -I.                     \
    -Idrivers/include       \
    -Ilib                   \
    -Iapp

# ── Assembler flags ───────────────────────────────────────────────────────────
ASFLAGS := $(ARCH_FLAGS) -g

# ── Linker flags ──────────────────────────────────────────────────────────────
# -nostdlib        : no libc, no libgcc
# -nostartfiles    : no compiler-provided crt0
# -T               : use our hand-written linker script
# --gc-sections    : remove unused sections (pairs with -ffunction/data-sections)
# --print-memory-usage : print Flash/SRAM usage after every link
LDFLAGS := \
    $(ARCH_FLAGS)               \
    -nostdlib                   \
    -nostartfiles               \
    -T $(LDSCRIPT)              \
    -Wl,-Map=$(MAP)             \
    -Wl,--gc-sections           \
    -Wl,--print-memory-usage

# ─────────────────────────────────────────────────────────────────────────────
# Build rules
# ─────────────────────────────────────────────────────────────────────────────

.PHONY: all clean qemu qemu-pty qemu-debug disasm size

all: $(ELF) size

# ── Link ──────────────────────────────────────────────────────────────────────
$(ELF): $(OBJS) $(LDSCRIPT)
	@mkdir -p $(dir $@)
	$(LD) $(LDFLAGS) $(OBJS) -o $@

# ── Compile C source ──────────────────────────────────────────────────────────
# $< = the .c file, $@ = the .o file
$(BUILD)/%.o: %.c
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS) -c $< -o $@

# ── Assemble .S source ────────────────────────────────────────────────────────
# GCC is used (not as), so #include and #define work in .S files
$(BUILD)/%.o: %.S
	@mkdir -p $(dir $@)
	$(AS) $(ASFLAGS) -c $< -o $@

# ─────────────────────────────────────────────────────────────────────────────
# Utility targets
# ─────────────────────────────────────────────────────────────────────────────

# Print section sizes (Flash = text+data, SRAM = data+bss)
size: $(ELF)
	@echo ""
	@$(SIZE) $(ELF)
	@echo ""

# Disassemble: shows interleaved C source and assembly
# Use this to verify the compiler did what you expected
# Read: objdump manual, --disassemble and --source flags
disasm: $(ELF)
	$(OBJDUMP) -d -S --visualize-jumps $(ELF) | less

# Run firmware in QEMU — UART output appears in this terminal
# -bios none    : no OpenSBI firmware layer, our code runs directly
# -kernel       : load ELF directly (QEMU parses ELF header for entry point)
# -nographic    : no GUI window, UART goes to stdout
qemu: $(ELF)
	qemu-system-riscv32            \
	    -machine virt              \
	    -cpu rv32                  \
	    -nographic                 \
	    -bios none                 \
	    -kernel $(ELF)

# Run QEMU with a PTY serial port — clean separation of UART from your shell.
# QEMU prints: "char device redirected to /dev/pts/X"
# Open a second terminal and run: screen /dev/pts/X
# Everything the firmware sends appears there. Type in that window to send RX.
# Kill with: Ctrl+A K (inside screen), or kill the QEMU process.
qemu-pty: $(ELF)
	qemu-system-riscv32            \
	    -machine virt              \
	    -cpu rv32                  \
	    -display none              \
	    -bios none                 \
	    -serial pty                \
	    -kernel $(ELF)

# Run QEMU and wait for GDB connection on port 3333
# -S  : freeze CPU at startup (do not execute until GDB says go)
# -gdb tcp::3333 : open GDB server on localhost:3333
qemu-debug: $(ELF)
	qemu-system-riscv32            \
	    -machine virt              \
	    -cpu rv32                  \
	    -nographic                 \
	    -bios none                 \
	    -kernel $(ELF)             \
	    -S -gdb tcp::3333

clean:
	rm -rf $(BUILD)