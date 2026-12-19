#!/bin/bash
set -e
module purge
module load cds/1.0
module load ddi/25.10.000
# moi duong dan luon xuat phat tu day
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"
# truyen tham so chu ky clock vao process genus
export CLK_PERIOD=${1:-10.0}
mkdir -p logs
genus -files scripts/run_genus.tcl -log logs/genus_${CLK_PERIOD}ns.log
