# Educational target: 100 MHz clock; no board pin or external IO constraints.
create_clock -name sys_clk -period 10.000 [get_ports clk]
