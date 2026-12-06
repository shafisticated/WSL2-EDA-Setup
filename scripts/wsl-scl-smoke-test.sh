#!/usr/bin/env bash
# wsl-scl-smoke-test.sh — check out a license from the running server and start fc_shell.
# Run as eda. Exits 0 only if the shell starts and executes Tcl with a checked-out license.
set -u

D=/opt/synopsys/tools/fusioncompiler/X-2025.06-SP3
PORT=${PORT:-28000}
OUT=$(mktemp /tmp/fc_smoke_XXXX.tcl)
trap 'rm -f "$OUT"' EXIT

cat > "$OUT" <<'TCL'
puts "SMOKE: shell started"
puts "SMOKE: version = [get_app_var sh_product_version]"
puts "SMOKE: done"
exit
TCL

echo "== server"
/opt/synopsys/tools/scl/2025.03/linux64/bin/lmstat -a -c "$PORT@localhost" 2>&1 \
  | grep -E 'license server UP|snpslmd: UP' || { echo "server not up"; exit 1; }

echo "== fc_shell"
log=$(mktemp /tmp/fc_smoke_log_XXXX)
SNPSLMD_LICENSE_FILE="$PORT@localhost" timeout 300 "$D/bin/fc_shell" -f "$OUT" >"$log" 2>&1
rc=$?
grep -E 'SMOKE|Version X-|Unable to get shell' "$log" | head -10

if [ "$rc" -eq 0 ] && grep -q 'SMOKE: done' "$log" && ! grep -q 'Unable to get shell' "$log"; then
  echo "RESULT: smoke test PASSED (exit 0, license checked out, Tcl executed)"
  rm -f "$log"
  exit 0
fi
echo "RESULT: smoke test FAILED (rc=$rc, log $log)"
exit 1
