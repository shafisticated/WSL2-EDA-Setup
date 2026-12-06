#!/usr/bin/env bash
# =============================================================================
# cc-install-stack.sh — Custom Compiler V-2023.12-SP1 :: INSTALL half (stages A–E)
# =============================================================================
#
# What this half does, and why each step is what it is:
#
#   A preflight   — fail cheap: right user, tools present, disk, media present.
#   B stage media — 9p is slow and lacks locking; copy to ext4 and verify the
#                   checksums the vendor readmes publish. The `.spf.partNN` files
#                   carry per-part headers, so they must NOT be concatenated by
#                   hand: the installer joins them itself.
#   C installer   — install Synopsys Installer from the vendor `.run` with `-dir`
#                   (the readme's install path, not a bare `-d` extraction).
#   D wipe        — remove old product trees so the install is genuinely fresh.
#   E install     — the readme's text installer, both products in one run, then
#                   assert the installer's own success lines and tree sizes.
#
# Duration: ~30 minutes, of which stage E is ~25.
#
# This script is the first half of the stack. It knows nothing about patching or
# licensing — that is `cc-postinstall-stack.sh`. Run them together with
# `cc-full-stack-test.sh`, or separately when only one half changed.
#
# Usage:
#   bash scripts/cc-install-stack.sh              # full install (destructive)
#   bash scripts/cc-install-stack.sh --preflight  # stage A only (changes nothing)
#
# Exit: 0 all stages passed, 1 a stage failed (summary names it and the log).
# =============================================================================
set -u
set -o pipefail
# Resolve our own directory so the script works from any cwd.
HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=/dev/null
. "$HERE/cc-stack-lib.sh"

PREFLIGHT=0
while [ $# -gt 0 ]; do
  case "$1" in
    --preflight) PREFLIGHT=1; shift ;;
    *) echo "unknown argument: $1 (use --preflight)" >&2; exit 2 ;;
  esac
done
cc_init_log cc-install

# ---------------------------------------------------------------------------
# A. PREFLIGHT
# ---------------------------------------------------------------------------
banner A "preflight"
say "  user      : $(id -un)"
[ "$(id -un)" = "eda" ] || fail "run as eda (non-root install, per vendor readme)"
say "  host      : $(uname -sr) $(cat /etc/redhat-release 2>/dev/null)"
for c in cksum md5sum sha256sum awk sed tar xterm; do
  command -v "$c" >/dev/null 2>&1 || fail "required command missing: $c"
done
say "  commands  : cksum/md5sum/sha256sum/awk/sed/tar/xterm present"
# Both trees are ~38 GB; require 40 GB free before touching anything.
free_mb=$(df -Pm /home | awk 'NR==2 {print $4}')
say "  /home free: ${free_mb} MB"
assert_ge "free space on /home (MB)" "$free_mb" 40000
# Media: both products' file sets, plus the installer .run and the ECC patcher.
for f in customcompiler_vV-2023.12-SP1_common.spf \
         customcompiler_vV-2023.12-SP1_linux64.spf.part00 \
         customcompiler_vV-2023.12-SP1_linux64.spf.part01 \
         primewave_vV-2023.12-SP1_common.spf.part00 \
         primewave_vV-2023.12-SP1_common.spf.part01 \
         primewave_vV-2023.12-SP1_linux64.spf.part00 \
         primewave_vV-2023.12-SP1_linux64.spf.part01 \
         primewave_vV-2023.12-SP1_linux64.spf.part02; do
  assert_file "$MEDIA_ROOT/$f"
done
assert_file "$MEDIA_CRACK/SynopsysInstaller_v5.9/SynopsysInstaller_v5.9.run"
assert_file "$PATCH"
pass
# --preflight stops here: nothing has been modified at this point.
if [ "$PREFLIGHT" = "1" ]; then cc_summary; exit 0; fi

# ---------------------------------------------------------------------------
# B. STAGE MEDIA
# ---------------------------------------------------------------------------
banner B "stage media + verify checksums"
mkdir -p "$STAGE" || fail "cannot create $STAGE"
# Hardlink when the filesystem allows it (same file, no extra space), else copy.
for f in "$MEDIA_ROOT"/customcompiler_vV-2023.12-SP1_common.spf \
         "$MEDIA_ROOT"/customcompiler_vV-2023.12-SP1_linux64.spf.part0[01] \
         "$MEDIA_ROOT"/primewave_vV-2023.12-SP1_common.spf.part0[01] \
         "$MEDIA_ROOT"/primewave_vV-2023.12-SP1_linux64.spf.part0[0-2]; do
  b=$(basename "$f")
  if [ -f "$STAGE/$b" ] && [ "$(stat -c %s "$STAGE/$b")" = "$(stat -c %s "$f")" ]; then
    say "    present: $b"
  else
    ln -f "$f" "$STAGE/$b" 2>/dev/null || cp -f "$f" "$STAGE/$b" || fail "copy failed: $b"
    say "    staged : $b ($(stat -c %s "$STAGE/$b") bytes)"
  fi
done
# Remove any hand-joined .spf: it is invalid (per-part headers) and the installer
# would prefer it over the good .partNN set, failing with "not a tar archive".
rm -f "$STAGE/customcompiler_vV-2023.12-SP1_linux64.spf" \
      "$STAGE/primewave_vV-2023.12-SP1_linux64.spf" \
      "$STAGE/primewave_vV-2023.12-SP1_common.spf" 2>/dev/null || true
say "    (any self-joined .spf removed — installer joins .partNN itself)"
# md5 for Custom Compiler (values from customcompiler_INSTALL_README.txt).
assert_eq "md5 common.spf"     "$(md5sum "$STAGE/customcompiler_vV-2023.12-SP1_common.spf" | cut -d' ' -f1)" "$EXP_CC_COMMON_MD5"
assert_eq "md5 linux64.part00"  "$(md5sum "$STAGE/customcompiler_vV-2023.12-SP1_linux64.spf.part00" | cut -d' ' -f1)" "$EXP_CC_P00_MD5"
assert_eq "md5 linux64.part01"  "$(md5sum "$STAGE/customcompiler_vV-2023.12-SP1_linux64.spf.part01" | cut -d' ' -f1)" "$EXP_CC_P01_MD5"
# cksum for PrimeWave (the readme/checksum_info publishes cksum there).
i=0
for f in primewave_vV-2023.12-SP1_common.spf.part00 primewave_vV-2023.12-SP1_common.spf.part01 \
         primewave_vV-2023.12-SP1_linux64.spf.part00 primewave_vV-2023.12-SP1_linux64.spf.part01 \
         primewave_vV-2023.12-SP1_linux64.spf.part02; do
  assert_eq "cksum $f" "$(cksum "$STAGE/$f" | awk '{print $1}')" "${EXP_PW_CRC[$i]}"
  i=$((i+1))
done
pass

# ---------------------------------------------------------------------------
# C. INSTALL THE INSTALLER
# ---------------------------------------------------------------------------
banner C "install Synopsys Installer 5.9 from the media .run"
WORK=$(mktemp -d /tmp/cc-run.XXXXXX) || fail "mktemp failed"
cp -f "$MEDIA_CRACK/SynopsysInstaller_v5.9/SynopsysInstaller_v5.9.run" "$WORK/" || fail "copy .run failed"
chmod 755 "$WORK/SynopsysInstaller_v5.9.run"
assert_eq "md5 .run"    "$(md5sum "$WORK/SynopsysInstaller_v5.9.run" | cut -d' ' -f1)" "$EXP_RUN_MD5"
assert_eq "sha256 .run" "$(sha256sum "$WORK/SynopsysInstaller_v5.9.run" | cut -d' ' -f1)" "$EXP_RUN_SHA256"
rm -rf "$INSTALLER_DIR"
mkdir -p "$(dirname "$INSTALLER_DIR")"
"$WORK/SynopsysInstaller_v5.9.run" -dir "$INSTALLER_DIR" >>"$LOG" 2>&1 || fail "installer install failed (see log)"
assert_file "$INSTALLER_DIR/installer"
assert_file "$INSTALLER_DIR/batch_installer"
say "    installed: $INSTALLER_DIR/installer"
pass

# ---------------------------------------------------------------------------
# D. WIPE OLD TREES
# ---------------------------------------------------------------------------
banner D "remove existing product trees"
rm -rf "$TREE/customcompiler" "$TREE/primewave" \
       "$TREE/.installer/customcompiler" "$TREE/.installer/primewave" 2>/dev/null || true
say "    remaining in $TREE: $(ls -1 "$TREE" 2>/dev/null | tr '\n' ' ')"
pass

# ---------------------------------------------------------------------------
# E. INSTALL BOTH PRODUCTS
# ---------------------------------------------------------------------------
banner E "install Custom Compiler + PrimeWave (text installer)"
INST_LOG=/tmp/cc-installer-$(date +%H%M%S).log
# Prompt order (verified): source dir, then target dir; later prompts take the
# defaults, so extra newlines are harmless.
printf '%s\n%s\n\n\n\n\n\n\n' "$STAGE" "$TREE" \
  | timeout 2400 "$INSTALLER_DIR/installer" >"$INST_LOG" 2>&1
rc=$?
say "    installer rc=$rc  (log $INST_LOG)"
[ "$rc" = "0" ] || fail "installer exited $rc"
grep -q 'release of product customcompiler has finished successfully' "$INST_LOG" \
  || fail "customcompiler install not confirmed in $INST_LOG"
grep -q 'release of product primewave has finished successfully' "$INST_LOG" \
  || fail "primewave install not confirmed in $INST_LOG"
say "    ok   both products reported 'finished successfully'"
[ -d "$CC" ] || fail "missing tree: $CC"
[ -d "$PW" ] || fail "missing tree: $PW"
cc_mb=$(du -sm "$CC" | awk '{print $1}'); pw_mb=$(du -sm "$PW" | awk '{print $1}')
say "    sizes: customcompiler ${cc_mb} MB, primewave ${pw_mb} MB"
assert_ge "customcompiler tree (MB)" "$cc_mb" 10000
assert_ge "primewave tree (MB)"      "$pw_mb" 20000
pass

cc_summary
[ "$FAILED" = "0" ] && exit 0 || exit 1
