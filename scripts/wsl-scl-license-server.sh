#!/usr/bin/env bash
# wsl-scl-license-server.sh — start the working Synopsys license server for this host.
#
# Method (from the kit's scl2025 bundle): the vendor daemon is the patched snpslmd and
# the license is bound to hostid 0242ac110002. The MAC is not spoofed at the interface
# level; an LD_PRELOAD shim intercepts ioctl(SIOCGIFHWADDR) inside the FlexLM process
# tree so the daemon sees that hostid. Networking is untouched.
#
# Run as eda:  bash scripts/wsl-scl-license-server.sh [start|stop|status]
set -u

KIT=/home/eda/media/scl2025
LIC=/opt/synopsys/license/scl2025.dat
LOG=/var/tmp/lmgrd-scl2025.log
PORT=28000
LMBIN=/opt/synopsys/tools/scl/2025.03/linux64/bin

start() {
  stop >/dev/null 2>&1 || true
  cd "$KIT" || exit 1
  nohup env LD_PRELOAD="$KIT/snpslmd-hack.so" \
    /lib64/ld-linux-x86-64.so.2 ./lmgrd -z -c "$LIC" > "$LOG" 2>&1 &
  sleep 8
  status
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
