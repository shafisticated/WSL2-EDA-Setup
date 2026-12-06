#!/usr/bin/env bash
# Which features does CC request before LICENSE-010?
set -u
CC=/opt/synopsys/tools/customcompiler/V-2023.12-SP1
export DISPLAY=:0 SNPSLMD_LICENSE_FILE=28000@localhost FLEXLM_DIAGNOSTICS=3
LOG=/tmp/cc-diag-$(date +%H%M%S).log

timeout 180 "$CC/bin/custom_compiler" -gui true -batch true -command 'puts CC_SMOKE_OK' -log "$LOG" >/tmp/cc-stdout.log 2>&1
echo "rc=$?"
echo "== stdout (licence-related)"
grep -iE 'flexnet|feature|license|checkout|-5,|-1[0-9]{2},' /tmp/cc-stdout.log | head -20
echo
echo "== log (licence-related)"
grep -iE 'flexnet|feature:|license|Custom[A-Za-z]*|checkout' "$LOG" 2>/dev/null | tail -25
