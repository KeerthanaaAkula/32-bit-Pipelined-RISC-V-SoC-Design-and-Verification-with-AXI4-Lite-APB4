# Educational demo: dependent arithmetic and APB scratch round-trip
# Link/assemble at PC 0 if using a toolchain with .option norvc.
.option norvc
.text
.globl _start
_start:
    addi x5, x0, 5
    addi x6, x0, 3
    add  x7, x5, x6       # 8, exercises bypassing
    lui  x8, 0x40000      # MMIO base
    sw   x7, 4(x8)        # APB scratch
    lw   x9, 4(x8)        # AXI/APB read, load-to-store hazard
    sw   x9, 0(x8)        # GPIO/LED = 8
    ebreak                # terminal marker for this core
