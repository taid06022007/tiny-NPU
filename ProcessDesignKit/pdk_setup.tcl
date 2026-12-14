# =============================================================================
# FreePDK45 + NanGate Open Cell Library (45nm) - Common TCL Setup
# =============================================================================
# Dung chung cho: Cadence Genus (Synthesis), Cadence Innovus (P&R), OpenSTA
#
# Cach dung trong script TCL cua ban (khong can sua duong dan cung):
#   source "<duong_dan_tuong_doi>/ProcessDesignKit/pdk_setup.tcl"
#
# Vi du trong Genus:
#   source "../../ProcessDesignKit/pdk_setup.tcl"
#   read_libs $PDK_LIB_TYP
#   # (hoac multi-corner / worst-case: read_libs $PDK_LIB_WC)
# =============================================================================

set PDK_ROOT      [file normalize [file dirname [info script]]]
set FREEPDK45_DIR [file join $PDK_ROOT "freepdk-45nm"]

# --- 1. Timing / Power Liberty Libraries ---
set PDK_LIB_TYP   [file join $FREEPDK45_DIR "stdcells.lib"]       ;# Typical: TT, 1.10V,  25C
set PDK_LIB_WC    [file join $FREEPDK45_DIR "stdcells-wc.lib"]    ;# Worst  : SS, 0.95V, 125C
set PDK_LIB_BC    [file join $FREEPDK45_DIR "stdcells-bc.lib"]    ;# Best   : FF, 1.25V,   0C

# --- 2. Gate-Level Simulation Verilog Model ---
set PDK_STDCELL_V [file join $FREEPDK45_DIR "stdcells.v"]

# --- 3. Physical / P&R / Parasitic Files ---
set PDK_TECH_LEF    [file join $FREEPDK45_DIR "rtk-tech.lef"]
set PDK_STDCELL_LEF [file join $FREEPDK45_DIR "stdcells.lef"]
set PDK_LEF_LIST    [list $PDK_TECH_LEF $PDK_STDCELL_LEF]
set PDK_CAPTABLE    [file join $FREEPDK45_DIR "rtk-typical.captable"]

# --- 4. Signoff / Layout Files ---
set PDK_GDS        [file join $FREEPDK45_DIR "stdcells.gds"]
set PDK_CDL        [file join $FREEPDK45_DIR "stdcells.cdl"]
set PDK_STREAM_MAP [file join $FREEPDK45_DIR "rtk-stream-out.map"]
set PDK_DRC_RULE   [file join $FREEPDK45_DIR "calibre-drc-block.rule"]
set PDK_LVS_RULE   [file join $FREEPDK45_DIR "calibre-lvs.rule"]

# --- 5. Nap cac bien cau hinh cong nghe tu adk.tcl ---
# (ADK_PROCESS, ADK_DRIVING_CELL, ADK_FILLER_CELLS, ADK_TIE_CELLS, ADK_WELL_TAP_CELL, ...)
set PDK_ADK_TCL [file join $FREEPDK45_DIR "adk.tcl"]
if {[file exists $PDK_ADK_TCL]} {
    source $PDK_ADK_TCL
} else {
    puts "ERROR: Khong tim thay $PDK_ADK_TCL"
}

# --- 6. Kiem tra ton tai cac file cot loi ---
foreach _pdk_file [list $PDK_LIB_TYP $PDK_LIB_WC $PDK_LIB_BC $PDK_STDCELL_V $PDK_TECH_LEF $PDK_STDCELL_LEF $PDK_CAPTABLE] {
    if {![file exists $_pdk_file]} {
        puts "ERROR: Thieu file PDK: $_pdk_file"
    }
}
unset _pdk_file

puts "INFO: Da nap FreePDK45 (45nm) tu $FREEPDK45_DIR"
puts "      Typical Lib : $PDK_LIB_TYP"
puts "      Worst Lib   : $PDK_LIB_WC"
puts "      Best Lib    : $PDK_LIB_BC"
puts "      StdCell .v  : $PDK_STDCELL_V"
