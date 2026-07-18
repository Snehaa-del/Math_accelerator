`timescale 1 ps / 1 ps
module system_wrapper
   (clk_in1_0,
    uart_rtl_0_rxd,
    uart_rtl_0_txd);
  input clk_in1_0;
  input uart_rtl_0_rxd;
  output uart_rtl_0_txd;
  wire clk_in1_0;
  wire uart_rtl_0_rxd;
  wire uart_rtl_0_txd;
  system system_i
       (.clk_in1_0(clk_in1_0),
        .uart_rtl_0_rxd(uart_rtl_0_rxd),
        .uart_rtl_0_txd(uart_rtl_0_txd));
endmodule
