# PYNQ-Z2 standalone PL demo

This target is specific to the PYNQ-Z2 (xc7z020clg400-1); it is not a generic PYNQ constraint set. It implements the RV32 demo in programmable logic, without a Zynq PS design.

## Build
From the repository root: `vivado -mode batch -source scripts/pynq_z2_build.tcl`

Status: UNVERIFIED. Vivado could not find the Zynq-7000 part; no synthesis or bitstream ran. No hardware test.

H16 requires the PHY-sourced 125 MHz clock to be running; this design does not initialize the PHY or PS.