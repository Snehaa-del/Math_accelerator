# Clock Signal (100 MHz oscillator)
set_property -dict { PACKAGE_PIN W5   IOSTANDARD LVCMOS33 } [get_ports clk_in1_0]
create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports clk_in1_0]

# USB-UART Bridge Pins for Basys 3
# RXD: FPGA input (receives data from PC)
set_property -dict { PACKAGE_PIN B18   IOSTANDARD LVCMOS33 } [get_ports uart_rtl_0_rxd]
# TXD: FPGA output (transmits data to PC)
set_property -dict { PACKAGE_PIN A18   IOSTANDARD LVCMOS33 } [get_ports uart_rtl_0_txd]
