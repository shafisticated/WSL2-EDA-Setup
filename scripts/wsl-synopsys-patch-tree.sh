#!/usr/bin/env bash
# Patch the Fusion Compiler tree with the kit's ECC/checksum patchers.
# pubkey_verify writes patch_log.txt in the CWD, so -r can revert.
set -u
M="/home/eda/media/Synopsys_Fusion_Compiler_vX-2025.06_SP3/Synopsys Fusion Compiler vX-2025.06 SP3/crack/crack"
D=/opt/synopsys/tools/fusioncompiler/X-2025.06-SP3
LOG=/tmp/fc-patch.log

cd "$D" || exit 1
{
  echo "== pubkey_verify -y start $(date)"
  "$M/pubkey1.6/pubkey_verify" -y 2>&1 | tail -25
  echo "== synopsys_checksum -y start $(date)"
  "$M/pubkey1.6/synopsys_checksum" -y 2>&1 | tail -25
  echo "== done $(date)"
  echo "== patch_log"
  ls -l "$D/patch_log.txt" 2>/dev/null
  wc -l "$D/patch_log.txt" 2>/dev/null
} 2>&1 | tee "$LOG"
