#!/bin/bash
set -e
# Cau hinh moi truong EDA (bo dau '#' va dien dung duong dan server cua ban)
# source /path/to/your/cadence_env.sh
# module load xcelium
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"xxvcvxc

# Neu chua co bo test vector thi goi Python sinh truoc
if [ ! -f "../vectors/case1/mat_A.hex" ]; then
    python3 ../python/gen_test_vectors.py
fi

# Chay Xcelium (khong truyen +CASE => tb_gemm_sram tu chay du Case 1, 2, 3)
xrun -64bit -sv -clean -access +rwc \
     -define CADENCE \
     -timescale 1ns/1ps \
     -top tb_gemm_sram \
     -f filelist.f \
     -l xrun.log
