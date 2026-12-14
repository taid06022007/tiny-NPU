#!/usr/bin/env bash
# =============================================================================
# FreePDK45 + NanGate Open Cell Library (45nm)
# Cau hinh moi truong cho Flow: RTL -> Synthesis -> Gate-Level Simulation (GLS)
# =============================================================================
# Cach dung:
#   1) Nap bien moi truong trong terminal hoac script (bash/zsh):
#        source ProcessDesignKit/pdk_env.sh
#   2) Chay truc tiep de kiem tra duong dan va du file PDK:
#        bash ProcessDesignKit/pdk_env.sh
# =============================================================================

if [ -n "${BASH_SOURCE[0]:-}" ]; then
    _PDK_SCRIPT_PATH="${BASH_SOURCE[0]}"
elif [ -n "${ZSH_VERSION:-}" ]; then
    _PDK_SCRIPT_PATH="${(%):-%x}"
else
    _PDK_SCRIPT_PATH="$0"
fi

export PDK_ROOT="$(cd "$(dirname "$_PDK_SCRIPT_PATH")" && pwd)"
export FREEPDK45_DIR="${PDK_ROOT}/freepdk-45nm"

# 1. Liberty timing/power libraries (dung cho Synthesis & STA: Genus, Yosys, OpenSTA)
export PDK_LIB_TYP="${FREEPDK45_DIR}/stdcells.lib"        # Typical : TT, 1.10V,  25C
export PDK_LIB_WC="${FREEPDK45_DIR}/stdcells-wc.lib"      # Worst   : SS, 0.95V, 125C (Setup)
export PDK_LIB_BC="${FREEPDK45_DIR}/stdcells-bc.lib"      # Best    : FF, 1.25V,   0C (Hold)

# 2. Verilog Standard Cell Model (dung cho Gate-Level Simulation: Xcelium, ModelSim, Icarus, Vivado xsim)
export PDK_STDCELL_V="${FREEPDK45_DIR}/stdcells.v"

# Kiem tra nhanh cac file cot loi
_pdk_missing=0
for _f in "$PDK_LIB_TYP" "$PDK_LIB_WC" "$PDK_LIB_BC" "$PDK_STDCELL_V"; do
    if [ ! -f "$_f" ]; then
        echo "[PDK ERROR] Khong tim thay file: $_f" >&2
        _pdk_missing=1
    fi
done

if [ "$_pdk_missing" -eq 0 ]; then
    echo "[PDK OK] FreePDK45 (45nm - Synthesis & GLS) san sang tai: $FREEPDK45_DIR"
    echo "  - Liberty (Typical) : $PDK_LIB_TYP"
    echo "  - Liberty (Worst)   : $PDK_LIB_WC"
    echo "  - Liberty (Best)    : $PDK_LIB_BC"
    echo "  - Verilog GLS Model : $PDK_STDCELL_V"
fi

unset _PDK_SCRIPT_PATH _f _pdk_missing
