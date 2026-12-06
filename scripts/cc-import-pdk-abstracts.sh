#!/usr/bin/env bash
# Build OpenAccess standard-cell abstracts from the public LEF pairs.
set -euo pipefail
root=/home/eda/pdks
target="$root/cc-open-pdk"
importer=/opt/synopsys/tools/customcompiler/V-2023.12-SP1/bin/lef2oa
export SNPSLMD_LICENSE_FILE="${SNPSLMD_LICENSE_FILE:-28000@localhost}"
selection=${1:-all}
case "$selection" in
  all|sky130A_hd|gf180mcuD_7t5v0|ihp_sg13g2_stdcell|icsprout55_hvt) ;;
  *) echo "Unknown library: $selection" >&2; exit 2 ;;
esac
mkdir -p "$target"
cd "$target"
touch lib.defs

import_library() {
  local library=$1 technology=$2 cells=$3
  [[ "$selection" == all || "$selection" == "$library" ]] || return 0
  if [[ -e "$library" ]]; then
    echo "Output already exists: $target/$library" >&2
    return 1
  fi
  "$importer" -lib "$library" -libPath "$target/$library" \
    -libDefFile "$target/lib.defs" -lef "$technology $cells" \
    -view abstract -logFile "$target/$library.log" > "$target/$library.stdout" 2>&1
}

sky="$root/ciel/sky130A/libs.ref/sky130_fd_sc_hd"
gf="$root/ciel/gf180mcuD/libs.ref/gf180mcu_fd_sc_mcu7t5v0"
ihp="$root/ciel/ihp-sg13g2/libs.ref/sg13g2_stdcell/lef"
ics="$root/icsprout55"

import_library sky130A_hd "$sky/techlef/sky130_fd_sc_hd__nom.tlef" "$sky/lef/sky130_fd_sc_hd.lef"
import_library gf180mcuD_7t5v0 "$gf/techlef/gf180mcu_fd_sc_mcu7t5v0__nom.tlef" "$gf/lef/gf180mcu_fd_sc_mcu7t5v0.lef"
import_library ihp_sg13g2_stdcell "$ihp/sg13g2_tech.lef" "$ihp/sg13g2_stdcell.lef"
import_library icsprout55_hvt "$ics/prtech/techLEF/N551P6M_ecos.lef" "$ics/IP/STD_cell/ICsprout55_SC9T_BASIC_HVT/lef/ICsprout55_9THVT_basic.lef"
