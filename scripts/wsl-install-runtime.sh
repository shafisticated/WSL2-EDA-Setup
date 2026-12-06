#!/usr/bin/env bash
# wsl-install-runtime.sh — copy the runtime pieces out of the 9p repository onto ext4.
#
# WHY: Custom Compiler is launched with `-libDefFile` and `-tcl`, and both used to point
# into /mnt/e/… (the Windows drive mounted through 9p). That means the *product* reads
# its library definitions and startup Tcl over 9p on every launch: slow, and it breaks if
# the drive is unavailable or the repo directory is moved. The same applies to the
# launcher scripts themselves, which the shell aliases execute from /mnt/e.
#
# The repository stays the source of truth (git). This script installs the runtime copies
# under /home/eda and is idempotent — re-run it after editing anything it copies.
#
#   /home/eda/cc-config/lib.defs              vendor sample include
#   /home/eda/cc-config/pdk_lib.defs          default PDK library set
#   /home/eda/cc-config/pdk_profiles/*.defs   one technology each
#   /home/eda/cc-config/cc-pdk-display.tcl    palette loader used by -tcl
#   /home/eda/bin/*.sh                        launchers and licence helpers
#
# Run as eda:  bash scripts/wsl-install-runtime.sh
set -eu
HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
REPO=$(cd -- "$HERE/.." && pwd)
CFG=$HOME/cc-config
BIN=$HOME/bin

mkdir -p "$CFG/pdk_profiles" "$BIN"

echo "== config -> $CFG"
for f in lib.defs pdk_lib.defs; do
  install -m 644 "$REPO/$f" "$CFG/$f"
  echo "   $f"
done
install -m 644 "$REPO"/pdk_profiles/*.lib.defs "$CFG/pdk_profiles/"
echo "   pdk_profiles/ ($(ls -1 "$REPO"/pdk_profiles/*.lib.defs | wc -l) profiles)"
install -m 644 "$HERE/cc-pdk-display.tcl" "$CFG/cc-pdk-display.tcl"
echo "   cc-pdk-display.tcl"

echo "== scripts -> $BIN"
for f in cc-start.sh fc-start.sh wsl-scl-license-server.sh wsl-cc-display-fix.sh; do
  [ -f "$HERE/$f" ] || continue
  install -m 755 "$HERE/$f" "$BIN/$f"
  echo "   $f"
done

# The launcher resolves its config relative to its own directory; when installed under
# /home/eda/bin that would be /home/eda, so point it at cc-config explicitly.
echo
echo "== verify"
grep -q 'cc-config' "$BIN/cc-start.sh" && echo "   cc-start.sh resolves \$HOME/cc-config" \
  || echo "   WARNING: cc-start.sh does not reference cc-config"
echo "done — re-run after editing any copied file"
