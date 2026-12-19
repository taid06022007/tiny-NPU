# =============================================================================
# Cadence Genus Synthesis Script (Flat 1-Step — INT8 GEMM Engine + SRAM Macros)
# =============================================================================
set top_module   "gemm_top"
set CLK_PERIOD   [expr {[info exists env(CLK_PERIOD)] ? $env(CLK_PERIOD) : 10.0}]

# Tu dong xac dinh thu muc goc du an tu vi tri script (syn/scripts/run_genus.tcl)
set script_dir   [file dirname [file normalize [info script]]]
set syn_dir      [file dirname $script_dir]
set project_dir  [file dirname $syn_dir]
set repo_root    [file dirname $project_dir]
set rtl_dir      "$project_dir/rtl"
set macro_dir    "$project_dir/sram_macros"
set output_dir   "$syn_dir/outputs"
set report_dir   "$syn_dir/reports"
file mkdir $output_dir $report_dir

# Cau hinh CPU
set_db max_cpus_per_server 8

# Nap thu vien Liberty (.lib) — dat standard_lib dau tien de lay he don vi chuan (1ns / 1ff)
set repo_std_lib   "$repo_root/ProcessDesignKit/freepdk-45nm/stdcells.lib"
set server_std_lib "$project_dir/pdk/NangateOpenCellLibrary_typical.lib"
if {[file exists $repo_std_lib]} {
    set standard_lib $repo_std_lib
} elseif {[file exists $server_std_lib]} {
    set standard_lib $server_std_lib
} else {
    puts "ERROR: Standard cell library not found!"
    puts "       Checked: $repo_std_lib"
    puts "       Checked: $server_std_lib"
    exit 1
}
set sram4k_lib   "$macro_dir/dpram_1rw_1r_4096x8_TT_1p0V_25C.lib"
set sram256_lib  "$macro_dir/dpram_1rw_1r_256x8_TT_1p0V_25C.lib"

read_libs [list $standard_lib $sram4k_lib $sram256_lib]

# Doc RTL Verilog (INT8 only) va Elaborate
set_db init_hdl_search_path [list "$rtl_dir/pkg" "$rtl_dir/mem" "$rtl_dir/gemm"]
set rtl_files [list \
    "$rtl_dir/mem/sram_dp.v" \
    "$rtl_dir/gemm/mac_int8.v" \
    "$rtl_dir/gemm/pe.v" \
    "$rtl_dir/gemm/systolic_array.v" \
    "$rtl_dir/gemm/gemm_ctrl.v" \
    "$rtl_dir/gemm/gemm_top.v" \
]

read_hdl -sv -define USE_SRAM_MACRO $rtl_files
elaborate $top_module

# Kiem tra thieu module va black box
check_design -unresolved > "$output_dir/check_design.rpt"

# Doc rang buoc thoi gian (.sdc) va kiem tra timing intent
read_sdc "$syn_dir/constraints/gemm_top.sdc"
check_timing_intent -verbose > "$output_dir/check_timing.rpt"

# Tong hop logic phang (Flat) 3 giai doan
set_db auto_ungroup none
set_db syn_generic_effort medium
set_db syn_map_effort     medium
set_db syn_opt_effort     medium

syn_generic
syn_map
syn_opt

# Xuat bao cao PPA
report_qor                                 > "$report_dir/qor.rpt"
report_timing -max_paths 10 -nworst 1      > "$report_dir/timing_setup.rpt"
report_timing -path_type full -max_paths 3 > "$report_dir/timing_critical_full.rpt"
report_area                                > "$report_dir/area.rpt"
report_gates                               > "$report_dir/gates.rpt"
report_power                               > "$report_dir/power.rpt"

# Xuat Gate-Level Netlist, SDC va SDF
write_hdl  > "$output_dir/${top_module}_netlist.v"
write_sdc  > "$output_dir/${top_module}_post_syn.sdc"
write_sdf -timescale ns -nonegchecks -recrem split -edges check_edge \
           > "$output_dir/${top_module}.sdf"

puts "=== DONE: $top_module (CLK_PERIOD = ${CLK_PERIOD} ns) ==="
gui_show
