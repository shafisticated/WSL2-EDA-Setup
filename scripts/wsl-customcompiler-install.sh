#!/usr/bin/env bash
# Install Synopsys Custom Compiler V-2023.12-SP1 via Installer 5.9 batch mode (as eda).
set -u
set -o pipefail
SRC=/home/eda/media/customcompiler-V-2023.12-SP1
TARGET=/opt/synopsys/tools
PROBE=/tmp/synop-installer-probe
KIT='/mnt/d/Downloads/Synopsys_Custom_Compiler_vV-2023.12_SP1/Synopsys Custom Compiler vV-2023.12 SP1 Linux/Crack/SynopsysInstaller_v5.9'

# 1. make sure the Installer 5.9 is extracted
if [ ! -x "$PROBE/batch_installer" ]; then
  echo "== extracting SynopsysInstaller 5.9"
  mkdir -p "$PROBE" || exit 1
  cp -f "$KIT/SynopsysInstaller_v5.9.run" /tmp/ || exit 1
  chmod +x /tmp/SynopsysInstaller_v5.9.run
  cd "$PROBE" || exit 1
  /tmp/SynopsysInstaller_v5.9.run -d "$PROBE" >/tmp/installer_extract.log 2>&1 || {
    echo "extract failed; see /tmp/installer_extract.log"; tail -5 /tmp/installer_extract.log; exit 1; }
fi
echo "== batch_installer: $(ls -l "$PROBE/batch_installer" | awk '{print $5}') bytes"

# Reject a prejoined platform file whose part headers would corrupt extraction.
if [ -e "$SRC/customcompiler_vV-2023.12-SP1_linux64.spf" ]; then
  echo "error: inspect the unverified joined platform SPF before installing" >&2
  exit 1
fi

echo "== source"
ls -l "$SRC"/*.spf

echo "== install start $(date)"
cd "$PROBE" || exit 1
./batch_installer -allprods -source "$SRC" -target "$TARGET" -platform linux64 2>&1 | tail -30
installer_rc=${PIPESTATUS[0]}
echo "== install rc=$installer_rc  $(date)"
[ "$installer_rc" -eq 0 ] || exit "$installer_rc"

echo "== install tree"
ls -1 "$TARGET" 2>/dev/null
find "$TARGET" -maxdepth 3 -type d -name 'V-2023.12*' 2>/dev/null | head
