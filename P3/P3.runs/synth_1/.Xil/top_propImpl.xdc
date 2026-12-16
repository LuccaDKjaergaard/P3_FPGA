set_property SRC_FILE_INFO {cfile:C:/Users/ldybt/Documents/GitHub/P3_FPGA/P3/P3.srcs/constrs_1/imports/imports/CmodA7.xdc rfile:../../../P3.srcs/constrs_1/imports/imports/CmodA7.xdc id:1} [current_design]
set_property SRC_FILE_INFO {cfile:C:/Users/ldybt/Documents/GitHub/P3_FPGA/P3/P3.srcs/constrs_1/imports/imports/multicycle.tcl rfile:../../../P3.srcs/constrs_1/imports/imports/multicycle.tcl id:2 unmanaged:yes} [current_design]
set_property src_info {type:XDC file:1 line:3 export:INPUT save:INPUT read:READ} [current_design]
set_property -dict { PACKAGE_PIN L17 IOSTANDARD LVCMOS33 } [get_ports { sysclk }]
set_property src_info {type:XDC file:1 line:7 export:INPUT save:INPUT read:READ} [current_design]
set_property -dict { PACKAGE_PIN G3 IOSTANDARD LVCMOS33 } [get_ports { xadc_p }]
set_property src_info {type:XDC file:1 line:8 export:INPUT save:INPUT read:READ} [current_design]
set_property -dict { PACKAGE_PIN G2 IOSTANDARD LVCMOS33 } [get_ports { xadc_n }]
set_property src_info {type:XDC file:1 line:11 export:INPUT save:INPUT read:READ} [current_design]
set_property -dict { PACKAGE_PIN J19 IOSTANDARD LVCMOS33 PULLUP TRUE } [get_ports { sda }]
set_property src_info {type:XDC file:1 line:12 export:INPUT save:INPUT read:READ} [current_design]
set_property -dict { PACKAGE_PIN K18 IOSTANDARD LVCMOS33 PULLUP TRUE } [get_ports { scl }]
set_property src_info {type:XDC file:1 line:15 export:INPUT save:INPUT read:READ} [current_design]
set_property -dict { PACKAGE_PIN J18 IOSTANDARD LVCMOS33 } [get_ports { uart_tx }]
set_property src_info {type:XDC file:2 line:23 export:INPUT save:NONE read:READ} [current_design]
set_div_mcp adc_sum mean_value # mean
set_property src_info {type:XDC file:2 line:24 export:INPUT save:NONE read:READ} [current_design]
set_div_mcp sum_squared variance_value # variance
set_property src_info {type:XDC file:2 line:27 export:INPUT save:NONE read:READ} [current_design]
set_div_mcp max_squared crest_value
set_property src_info {type:XDC file:2 line:28 export:INPUT save:NONE read:READ} [current_design]
set_div_mcp variance_value crest_value
set_property src_info {type:XDC file:2 line:30 export:INPUT save:NONE read:READ} [current_design]
set_div_mcp msd_sum msd_value # MSD
set_property src_info {type:XDC file:2 line:31 export:INPUT save:NONE read:READ} [current_design]
set_div_mcp sum_fourth moment4 # fourth central moment
set_property src_info {type:XDC file:2 line:34 export:INPUT save:NONE read:READ} [current_design]
set_div_mcp moment4 kurtosis_value
set_property src_info {type:XDC file:2 line:35 export:INPUT save:NONE read:READ} [current_design]
set_div_mcp variance_squared kurtosis_value
