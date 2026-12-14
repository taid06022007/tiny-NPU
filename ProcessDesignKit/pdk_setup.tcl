# =============================================================================
# FreePDK45 + NanGate Open Cell Library (45nm) - TCL Setup (Synthesis & STA)
# =============================================================================
# Dung cho: Cadence Genus (Synthesis) / OpenSTA
#
# Cach dung trong script TCL (tu dong lay duong dan, khong can sua cung):
#   source "../../ProcessDesignKit/pdk_setup.tcl"
#   read_libs $PDK_LIB_TYP
# =============================================================================

set PDK_ROOT      [file normalize [file dirname [info script]]]
set FREEPDK45_DIR [file join $PDK_ROOT "freepdk-45nm"]

# --- 1. Thu vien Liberty (.lib) cho Synthesis & Timing Analysis ---
set PDK_LIB_TYP   [file join $FREEPDK45_DIR "stdcells.lib"]       ;# Typical: TT, 1.10V,  25C
set PDK_LIB_WC    [file join $FREEPDK45_DIR "stdcells-wc.lib"]    ;# Worst  : SS, 0.95V, 125C (Setup)
set PDK_LIB_BC    [file join $FREEPDK45_DIR "stdcells-bc.lib"]    ;# Best   : FF, 1.25V,   0C (Hold)

# --- 2. Mo hinh Verilog (.v) cho Gate-Level Simulation ---
set PDK_STDCELL_V [file join $FREEPDK45_DIR "stdcells.v"]

# --- 3. Tham so co ban cho rang buoc Synthesis (SDC) ---
set PDK_PROCESS          45        ;# Cong nghe 45nm
set PDK_DRIVING_CELL     "INV_X2"  ;# Cell gia lap bo lai dau vao (set_driving_cell)
set PDK_TYPICAL_LOAD_FF  7         ;# Tai dien dung dau ra dien hinh (7 fF ~ INV_X4)

# --- 4. Kiem tra ton tai cac file cot loi ---
foreach _pdk_file [list $PDK_LIB_TYP $PDK_LIB_WC $PDK_LIB_BC $PDK_STDCELL_V] {
    if {![file exists $_pdk_file]} {
        puts "ERROR: Thieu file PDK: $_pdk_file"
    }
}
unset _pdk_file

puts "INFO: Da nap FreePDK45 (45nm - Synthesis & GLS) tu $FREEPDK45_DIR"
puts "      Typical Lib : $PDK_LIB_TYP"
puts "      Worst Lib   : $PDK_LIB_WC"
puts "      Best Lib    : $PDK_LIB_BC"
puts "      StdCell .v  : $PDK_STDCELL_V"
