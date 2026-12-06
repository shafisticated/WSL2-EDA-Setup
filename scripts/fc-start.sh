#!/usr/bin/env bash
# fc-start.sh — launch the Fusion Compiler GUI at its home/start screen.
#
# Usage: bash scripts/fc-start.sh
set -u

D=/opt/synopsys/tools/fusioncompiler/X-2025.06-SP3
LMBIN=/opt/synopsys/tools/scl/2025.03/linux64/bin
PORT=28000
LOG=/tmp/fc-gui.log
HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

export DISPLAY="${DISPLAY:-:0}"

# ---- 1. licence server -------------------------------------------------------
if ! "$LMBIN/lmstat" -a -c "$PORT@localhost" 2>/dev/null | grep -q 'snpslmd: UP'; then
  echo "licence server not up — starting it..."
  bash "$HERE/wsl-scl-license-server.sh" start >/dev/null 2>&1
  for _ in $(seq 1 30); do
    "$LMBIN/lmstat" -a -c "$PORT@localhost" 2>/dev/null | grep -q 'snpslmd: UP' && break
    sleep 1
  done
fi
if ! "$LMBIN/lmstat" -a -c "$PORT@localhost" 2>/dev/null | grep -q 'snpslmd: UP'; then
  echo "error: licence server did not come up on $PORT" >&2
  exit 1
fi
echo "licence server: UP (port $PORT)"

# ---- 2. single instance ------------------------------------------------------
if pgrep -f dgcom_exec >/dev/null 2>&1; then
  echo "Fusion Compiler GUI is already running — not starting another."
  xwininfo -root -tree 2>/dev/null | grep 'Fusion Compiler -' | head -1
  exit 0
fi

# ---- 2b. D-Bus session bus ---------------------------------------------------
# A stale socket (file present, no daemon) makes the GUI come up and then close again.
# Verify a daemon actually answers; recreate the bus if not.
BUS="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/bus"
bus_alive() {
  dbus-send --session --print-reply --dest=org.freedesktop.DBus \
    /org/freedesktop/DBus org.freedesktop.DBus.ListNames >/dev/null 2>&1
}
if ! bus_alive; then
  mkdir -p "$(dirname "$BUS")" 2>/dev/null || true
  rm -f "$BUS"
  if command -v dbus-daemon >/dev/null 2>&1; then
    dbus-daemon --session --address="unix:path=$BUS" --fork --nopidfile 2>/dev/null
    export DBUS_SESSION_BUS_ADDRESS="unix:path=$BUS"
    sleep 1
  fi
fi
if bus_alive; then
  echo "session bus: OK ($BUS)"
else
  echo "warning: no working D-Bus session bus; the GUI may exit right after opening" >&2
fi

# ---- 3. launch ---------------------------------------------------------------
cd -- "$HOME" || exit 1
SNPSLMD_LICENSE_FILE="$PORT@localhost" setsid -f xterm -iconic -T "Fusion Compiler console" \
  -e "$D/bin/fc_shell" -no_log -gui </dev/null >"$LOG" 2>&1 || exit 1

echo "starting Fusion Compiler (log: $LOG) ..."

# ---- 4. wait for the home window --------------------------------------------
title=""
for _ in $(seq 1 60); do
  sleep 2
  title=$(xwininfo -root -tree 2>/dev/null | grep -o 'Fusion Compiler - [^"]*' | head -1)
  [ -n "$title" ] && break
done

if [ -z "$title" ]; then
  echo "error: no Fusion Compiler window appeared; see $LOG" >&2
  tail -5 "$LOG" >&2
  exit 1
fi

echo "home screen up: $title"
xwininfo -root -tree 2>/dev/null | grep 'Fusion Compiler -' | head -1
