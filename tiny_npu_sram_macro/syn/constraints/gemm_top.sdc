# Clock chinh
if {![info exists CLK_PERIOD]} {
    set CLK_PERIOD 10.0
}
create_clock -name clk -period $CLK_PERIOD [get_ports clk]
set_clock_uncertainty -setup [expr {$CLK_PERIOD * 0.05}] [get_clocks clk]
set_clock_uncertainty -hold  0.10                        [get_clocks clk]
set_clock_transition         0.10                        [get_clocks clk]

# Timing exception (Reset bat dong bo)
set_false_path -from [get_ports rst_n]

# Rang buoc tre vao / ra (~25% chu ky cho Setup, 0.10ns cho Hold)
set non_clk_inputs [remove_from_collection [all_inputs] [get_ports {clk rst_n}]]

set_input_delay  -clock clk -max [expr {$CLK_PERIOD * 0.25}] $non_clk_inputs
set_input_delay  -clock clk -min 0.10                        $non_clk_inputs

set_output_delay -clock clk -max [expr {$CLK_PERIOD * 0.25}] [all_outputs]
set_output_delay -clock clk -min 0.10                        [all_outputs]

# Bo lai dau vao (driving cell) & tai dien dung dau ra (load)
set_driving_cell -lib_cell INV_X2 -pin ZN $non_clk_inputs
set_load 7.0 [all_outputs]

# Gioi han Fanout
set_max_fanout 16 [current_design]
