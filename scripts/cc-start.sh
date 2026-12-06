#!/usr/bin/env bash
# Launch the verified Custom Compiler home window as eda.
set -eu

D=/opt/synopsys/tools/customcompiler/V-2023.12-SP1
LMBIN=/opt/synopsys/tools/scl/2025.03/linux64/bin
HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

usage() {
  echo "Usage: ccstart [-tech {gt2n|asap7|freepdk45|sky130a|gf180mcud|ihp-sg13g2|icsprout55}]"
}

lib_defs="$HERE/../pdk_lib.defs"
# Runtime copies live on ext4 (scripts/wsl-install-runtime.sh): the tool must not read its
# library definitions or startup Tcl over 9p. Fall back to the repository for development.
if [ -d "$HOME/cc-config" ]; then
  CFG=$HOME/cc-config
  lib_defs="$CFG/pdk_lib.defs"
  DISPLAY_TCL="$CFG/cc-pdk-display.tcl"
else
  CFG="$HERE/.."
  DISPLAY_TCL="$HERE/cc-pdk-display.tcl"
fi
tech=all
export CC_START_PALETTE=
if (( $# )); then
  if [[ $# == 1 && ( $1 == --help || $1 == -h ) ]]; then
    usage
    exit 0
  fi
  if [[ $# != 2 || $1 != -tech ]]; then
    usage >&2
    exit 2
  fi
  tech=${2,,}
  case "$tech" in
    gt2n) CC_START_PALETTE=/home/eda/display/gt2n/gt2_layer_colors.tcl ;;
    asap7|freepdk45) CC_START_PALETTE="/home/eda/display/$tech/display.drf" ;;
    sky130a|gf180mcud|ihp-sg13g2|icsprout55)
      echo "No Custom Compiler DRF for $tech. Using default display resources." >&2
      ;;
    *)
      usage >&2
      exit 2
      ;;
  esac
  if [[ -n "$CC_START_PALETTE" && ! -r "$CC_START_PALETTE" ]]; then
    echo "error: cannot read $CC_START_PALETTE" >&2
    exit 1
  fi
  lib_defs="$CFG/pdk_profiles/$tech.lib.defs"
fi
export CC_START_TECH="$tech"

export DISPLAY="${DISPLAY:-:0}"
export SNPSLMD_LICENSE_FILE=28000@localhost
export PATH="/opt/synopsys/tools/primewave/V-2023.12-SP1/bin:$PATH"
# FreePDK45 contact layouts use the kit's CiraNova PyCell module.
freepdk45_cni=/home/eda/pdks/freepdk45/FreePDK45/ncsu_basekit/techfile/cni
if [[ -d "$freepdk45_cni/pycells" ]]; then
  export PYTHONPATH="$freepdk45_cni${PYTHONPATH:+:$PYTHONPATH}"
fi
# The tool's wrapper exports SYNOPSYS_CUSTOM_TIMEOUT=30 by default. With that
# value an unattended session closes itself after ~30 s — which looks exactly
# like "the app launched and then disappeared". Raise it for interactive use.
# (Launching through the "Custom Compiler console" xterm also matters: the tool
# wants a real terminal, the same lesson as Fusion Compiler.)
export SYNOPSYS_CUSTOM_TIMEOUT="${SYNOPSYS_CUSTOM_TIMEOUT:-86400}"

# The displayed GUI needs the legacy-HAL correction in custom_shell; without it
# the process dies before the home window. The helper is idempotent and verifies
# both the pre- and post-patch hashes before touching anything.
if [ "$(md5sum "$D/linux64/platform/bin/custom_shell" | cut -d' ' -f1)" != "58dd234aba64fb0c6408d7990ef43879" ]; then
  echo "applying the legacy-HAL display correction to custom_shell..."
  bash "$HERE/wsl-cc-display-fix.sh" || exit 1
fi

if pgrep -u "$(id -u)" -f "$D/linux64/platform/bin/custom_compiler" >/dev/null; then
  if [[ "$tech" != all ]]; then
    echo "Close the running Custom Compiler session before starting the $tech profile." >&2
    exit 1
  fi
  echo "Custom Compiler is already running."
  exit 0
fi

if ! "$LMBIN/lmstat" -a -c "$SNPSLMD_LICENSE_FILE" 2>/dev/null | grep -q 'snpslmd: UP'; then
  bash "$HERE/wsl-scl-license-server.sh" start
fi
# A listed feature is not a grantable one: a daemon started on an edited licence
# lists everything and rejects every checkout with -53,147. Ask for a real checkout.
# The positive marker is required — a stopped daemon prints neither a grant nor the
# rejection, so "not rejected" alone would be a false pass.
licence_grants() {
  local out
  out=$("$LMBIN/lmutil" lmdiag -c "$SNPSLMD_LICENSE_FILE" CustomInfrastructure 2>&1) || return 1
  printf '%s\n' "$out" | grep -q 'cannot be checked out' && return 1
  printf '%s\n' "$out" | grep -qiE 'floating license|node-locked license' || return 1
  return 0
}
if ! licence_grants; then
  echo "licence lists CustomInfrastructure but rejects checkout — restarting the service"
  bash "$HERE/wsl-scl-license-server.sh" start
  licence_grants || { echo "error: licence still rejects CustomInfrastructure checkout" >&2; exit 1; }
fi
if ! "$LMBIN/lmstat" -f CustomInfrastructure -c "$SNPSLMD_LICENSE_FILE" 2>/dev/null | grep -q 'Users of CustomInfrastructure:'; then
  echo "error: CustomInfrastructure is unavailable on $SNPSLMD_LICENSE_FILE" >&2
  exit 1
fi

cd -- "$HOME"
console=(xterm -iconic -T "Custom Compiler console" -e "$D/bin/custom_compiler"
  -gui true -libDefFile "$lib_defs" -tcl "$DISPLAY_TCL" -log /tmp/cc-gui.log)
if dbus-send --session --print-reply --dest=org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus.ListNames >/dev/null 2>&1; then
  setsid -f "${console[@]}" </dev/null >/dev/null 2>&1
else
  setsid -f dbus-run-session -- "${console[@]}" </dev/null >/dev/null 2>&1
fi

for ((attempt = 0; attempt < 60; attempt++)); do
  if xwininfo -root -tree 2>/dev/null | grep -q 'Home - Custom Compiler'; then
    echo "Custom Compiler home window is ready."
    exit 0
  fi
  sleep 1
done
echo "error: home window did not appear; check /tmp/cc-gui.log" >&2
exit 1
