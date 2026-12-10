
## 12 MHz system clock:
set_property -dict { PACKAGE_PIN L17 IOSTANDARD LVCMOS33 } [get_ports { sysclk }]
create_clock -add -name sys_clk_pin -period 83.330 -waveform {0 41.665} [get_ports { sysclk }]

## XADC analog input (VAUX4):
set_property -dict { PACKAGE_PIN G3 IOSTANDARD LVCMOS33 } [get_ports { xadc_p }]
set_property -dict { PACKAGE_PIN G2 IOSTANDARD LVCMOS33 } [get_ports { xadc_n }]

## OLED I2C interface:
set_property -dict { PACKAGE_PIN J19 IOSTANDARD LVCMOS33 PULLUP TRUE } [get_ports { sda }]
set_property -dict { PACKAGE_PIN K18 IOSTANDARD LVCMOS33 PULLUP TRUE } [get_ports { scl }]

## USB UART transmission:
set_property -dict { PACKAGE_PIN J18 IOSTANDARD LVCMOS33 } [get_ports { uart_tx }]

## Configuration settings:
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]

## XADC enhanced linearity:
set_property BITSTREAM.GENERAL.XADCENHANCEDLINEARITY ON [current_design]
