#!/usr/bin/env bash
# Installs Synopsys Fusion Compiler vX-2025.06-SP3 via the Synopsys Installer 5.9 batch installer.
# Run as the non-root EDA user (the installer must not run as root):
#   wsl -d RHEL8 -u eda -- bash scripts/wsl-synopsys-install.sh
set -euo pipefail

SRC='/home/eda/media/Synopsys_Fusion_Compiler_vX-2025.06_SP3/Synopsys Fusion Compiler vX-2025.06 SP3'
BATCH='/tmp/synop-installer-probe/batch_installer'

if [ ! -d "$SRC" ]; then
  echo "error: staged source not found: $SRC" >&2
  echo "stage the media first (see docs/eda/synopsys-fusion-compiler-vX-2025.06-SP3.md)" >&2
  exit 1
fi
if [ ! -x "$BATCH" ]; then
  echo "error: Synopsys batch installer not found at $BATCH" >&2
  echo "run the SynopsysInstaller 5.9 self-extracting .run once to populate $BATCH" >&2
  exit 1
fi

echo "== running Synopsys Installer 5.9 batch install for Fusion Compiler X-2025.06-SP3"
cd /tmp/synop-installer-probe
./batch_installer -allprods -source "$SRC" -target /opt/synopsys/tools -platform linux64
echo "== Fusion Compiler install finished"
