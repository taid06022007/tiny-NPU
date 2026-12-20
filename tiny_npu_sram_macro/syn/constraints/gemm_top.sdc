# Bản chất là xét các thời gian cần thiết cho 2 biều thức sau 
# 1. T(clk to gemm_top) + T(propagation delay) + Tset + T(uncertainty,set)<= Tclock
# 2. T(clk to gemm_top) + T(propagation delay) >= T(hold) + T(uncertainty,hold)
# Clock chinh
if {![info exists CLK_PERIOD]} {
    set CLK_PERIOD 10.0
}
# Tao clock cho gemm_top
create_clock -name clk -period $CLK_PERIOD [get_ports clk]
# Tao khoang thoi gian uncertainty cho tset va thold
set_clock_uncertainty -setup [expr {$CLK_PERIOD * 0.05}] [get_clocks clk]
set_clock_uncertainty -hold  0.10                        [get_clocks clk]
set_clock_transition         0.10                        [get_clocks clk]
# khong toi uu timming tren duong xuat phat tu reset_n
set_false_path -from [get_ports rst_n]
# T(clock to gemm_top) , max dùng cho check set up violation
# min dùng cho check hold violation
set non_clk_inputs [remove_from_collection [all_inputs] [get_ports {clk rst_n}]]
set_input_delay  -clock clk -max [expr {$CLK_PERIOD * 0.25}] $non_clk_inputs
set_input_delay  -clock clk -min 0.10                        $non_clk_inputs
# Độ trễ tín hiệu sau khi đi ra khỏi chân của gemm_top , và từ thời điểm nó ra đến Host
set_output_delay -clock clk -max [expr {$CLK_PERIOD * 0.25}] [all_outputs]
set_output_delay -clock clk -min 0.10                        [all_outputs]
# (driving cell) , dung dau ra (load)
# nó chính là các gate logic AND , MUX trước khi vào các FF , ở đầu vào của của Port trước khi đi sâu vào bên trong gemm_top
set_driving_cell -lib_cell INV_X2 -pin ZN $non_clk_inputs
set_load 7.0 [all_outputs]
# So chan cong flip flop ma 1 ngo ra duy nhat phai keo cung luc
set_max_fanout 16 [current_design]
