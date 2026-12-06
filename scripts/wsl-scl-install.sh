#!/usr/bin/env bash
# Install SCL 2025.03 (patched, from the kit) and serve the license with its daemon.
set -u
M="/home/eda/media/Synopsys_Fusion_Compiler_vX-2025.06_SP3/Synopsys Fusion Compiler vX-2025.06 SP3/crack/crack"
STAGE=/home/eda/media/scl_v2025.03_patch
INST=/opt/synopsys/tools
LIC=/opt/synopsys/license/synopsys.dat

# stop the 2026.03 server first
pkill -f lmgrd >/dev/null 2>&1 || true
pkill -f snpslmd >/dev/null 2>&1 || true
sleep 1

# 1. unzip the patched 2025.03 kit onto ext4
rm -rf "$STAGE"; mkdir -p "$STAGE"
unzip -q -o "$M/scl_v2025.03_Linux.Patched.zip" -d "$STAGE"
SRC="$STAGE/scl_v2025.03_Linux.Patched"
ls -l "$SRC" "$SRC/Patch" | head -12

# 2. install via the vendor installer
cd /tmp/synop-installer-probe || exit 1
./batch_installer -allprods -source "$SRC" -target "$INST" -platform linux64 2>&1 | tail -8

D=$(ls -d "$INST"/scl/2025.03* 2>/dev/null | head -1)
echo "== installed dir: $D"
[ -n "${D:-}" ] || { echo "install failed"; exit 1; }

# 3. swap in the patched daemon (backup original)
B="$D/linux64/bin"
[ -f "$B/snpslmd.orig" ] || cp -p "$B/snpslmd" "$B/snpslmd.orig"
install -m 755 "$SRC/Patch/snpslmd" "$B/snpslmd"
echo "== daemon md5: $(md5sum "$B/snpslmd" | awk '{print $1}')"
"$B/lmutil" -v 2>&1 | head -1
"$B/snpslmd" -v 2>&1 | head -1

# 4. point the license at the 2025.03 daemon
sed -i "2s|.*|DAEMON snpslmd $B/snpslmd|" "$LIC"
sed -n '1,2p' "$LIC"

# 5. start and check
"$B/lmgrd" -c "$LIC" -l /opt/synopsys/license/lmgrd.log -2
echo "lmgrd rc=$?"
sleep 6
"$B/lmstat" -a -c 27050@localhost 2>&1 | head -14
echo "== log tail"
tail -10 /opt/synopsys/license/lmgrd.log
