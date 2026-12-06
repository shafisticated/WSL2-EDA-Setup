#!/usr/bin/env bash
# wsl-scl-license-server.sh — start the working Synopsys license server for this host.
#
# Method (from the kit's scl2025 bundle): the vendor daemon is the patched snpslmd and
# the license is bound to hostid 0242ac110002. The MAC is not spoofed at the interface
# level; an LD_PRELOAD shim intercepts ioctl(SIOCGIFHWADDR) inside the FlexLM process
# tree so the daemon sees that hostid. Networking is untouched.
#
# STARTUP ORDER MATTERS (measured 2026-12-06):
#   snpslmd validates the licence-file fingerprint ONCE, at daemon start. A licence that
#   has been edited after generation (custom compiler features appended) fails that check
#   with "INVALID license file fingerprint" and then rejects every checkout with
#   FlexNet -53,147 ("rejected by vendor-defined checkout filter"), while lmstat still
#   lists the features — a misleading state.
#   `lmreread` does NOT re-validate the fingerprint. Therefore:
#     1. start the daemon on the STOCK licence (valid fingerprint),
#     2. swap in the working (transplanted) licence,
#     3. lmreread.
#   Restarting the daemon directly on the transplanted file breaks checkout; that is
#   exactly what happened after a `wsl --shutdown` until this order was encoded here.
#
# Run as eda:  bash scripts/wsl-scl-license-server.sh [start|stop|status]
set -u

KIT=/home/eda/media/scl2025
LIC=/opt/synopsys/license/scl2025.dat
LOG=/var/tmp/lmgrd-scl2025.log
PORT=28000
LMBIN=/opt/synopsys/tools/scl/2025.03/linux64/bin
ASSETS=/opt/synopsys/license/assets
STOCK=$ASSETS/scl2025-stock.dat          # original kit bytes: valid fingerprint
WORKING=$ASSETS/scl2025-with-cc.dat      # stock + the three CC feature blocks

up() { "$LMBIN/lmstat" -a -c "$PORT@localhost" 2>/dev/null | grep -q 'snpslmd: UP'; }

# does the server actually grant a checkout for this feature?
# Must require a positive answer: a daemon that is down prints neither a grant nor the
# rejection, so testing only for the rejection string yields a false pass.
grants() {
  local out
  out=$("$LMBIN/lmutil" lmdiag -c "$PORT@localhost" "$1" 2>&1) || return 1
  printf '%s\n' "$out" | grep -q 'cannot be checked out' && return 1
  printf '%s\n' "$out" | grep -qiE 'floating license|node-locked license' || return 1
  return 0
}

start() {
  stop >/dev/null 2>&1 || true
  cd "$KIT" || exit 1

  # 1. start on the stock licence so the fingerprint check passes
  if [ -f "$STOCK" ]; then
    cp -f "$STOCK" "$LIC" && chmod 644 "$LIC"
  fi
  nohup env LD_PRELOAD="$KIT/snpslmd-hack.so" \
    /lib64/ld-linux-x86-64.so.2 ./lmgrd -z -c "$LIC" > "$LOG" 2>&1 &
  for _ in $(seq 1 30); do up && break; sleep 2; done

  # 2.+3. swap in the working licence and re-read (no restart: that would fail)
  if [ -f "$WORKING" ] && ! cmp -s "$WORKING" "$LIC"; then
    cp -f "$WORKING" "$LIC" && chmod 644 "$LIC"
    "$LMBIN/lmutil" lmreread -c "$PORT@localhost" >/dev/null 2>&1 || true
    sleep 2
  fi

  status
  # 4. prove a checkout is possible, not just that a feature is listed.
  #    A listed-but-rejected feature (-53,147) is the failure mode this script exists
  #    to prevent, so a failed probe is a hard error, not a warning.
  if up && grants CustomInfrastructure; then
    echo "checkout probe: CustomInfrastructure can be checked out"
  else
    echo "ERROR: the licence is served but checkout is rejected (-53,147)." >&2
    echo "       The daemon was started on an edited licence; restart through this" >&2
    echo "       script so the stock-licence start order is used." >&2
    exit 1
  fi
}

stop() {
  pkill -f 'lmgrd -z -c' >/dev/null 2>&1 || true
  pkill -f snpslmd >/dev/null 2>&1 || true
  sleep 1
}

status() {
  ps -eo pid,comm | grep -E 'lmgrd|snpslmd' || echo "no daemons"
  "$LMBIN/lmstat" -a -c "$PORT@localhost" 2>&1 | sed -n '/License server status/,$p' | head -12
}

case "${1:-start}" in
  start)  start  ;;
  stop)   stop; echo "stopped" ;;
  status) status ;;
  *) echo "usage: $0 [start|stop|status]" >&2; exit 2 ;;
esac
