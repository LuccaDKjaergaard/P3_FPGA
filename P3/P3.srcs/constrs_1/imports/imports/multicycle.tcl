# Multicycle constraints for statistical divisions

proc set_div_mcp {src dst} {

    set from_regs [get_cells -quiet -hierarchical -filter \
        "REF_NAME =~ FD* && NAME =~ *Calculations_inst/${src}_reg*"]

    set to_regs [get_cells -quiet -hierarchical -filter \
        "REF_NAME =~ FD* && NAME =~ *Calculations_inst/${dst}_reg*"]

    if {[llength $from_regs] == 0 ||
        [llength $to_regs] == 0} {

        error "Missing registers: $src -> $dst"
    }

    set to_pins [get_pins -of_objects $to_regs \
        -filter {REF_PIN_NAME == D}]

    if {[llength $to_pins] == 0} {
        error "Missing data pins: $dst"
    }

    set_multicycle_path 10 -setup \
        -from $from_regs -to $to_pins

    set_multicycle_path 9 -hold \
        -from $from_regs -to $to_pins
}


# Mean
set_div_mcp adc_sum mean_value


# Variance
set_div_mcp sum_squared variance_value


# Crest Factor squared
set_div_mcp max_squared crest_value
set_div_mcp variance_value crest_value


# MSD
set_div_mcp msd_sum msd_value


# Fourth central moment
set_div_mcp sum_fourth moment4


# Kurtosis
set_div_mcp moment4 kurtosis_value
set_div_mcp variance_squared kurtosis_value