#!/usr/bin/env bash
# =============================================================================
# cc-postinstall-stack.sh — Custom Compiler V-2023.12-SP1 :: POST-INSTALL half
# =============================================================================
#
# Runs against an already-installed pair of trees and does the work that makes
# the tools usable. This is the fast half (~1 minute) — deliberately separate
# from the 30-minute install so patches/licence can be re-verified cheaply.
#
#   F patch      — `1patch -ecc` (removes client-side ECC verification so the
#                  kit's signatures are accepted) + the legacy-HAL display
#                  correction on custom_shell (without it the GUI dies before
#                  its window; the patch makes a null HAL query report failure).
#   G licence    — ensure the vendor daemon is up, install the durable licence
#                  transplant, assert its md5 equals the host ledger value.
#   H tool check — `-help` runs; a probe exits 0 with the Tcl command executed
#                  and no FlexNet/LICENCE-010 error: licensing and GUI proven.
#   I regression — Fusion Compiler smoke test still passes (shared daemon).
#
# Usage:
#   bash scripts/cc-postinstall-stack.sh            # F→I against current trees
#   bash scripts/cc-postinstall-stack.sh --from G    # licence + checks only
#   bash scripts/cc-postinstall-stack.sh --from H    # checks only
#
# Exit: 0 all selected stages passed, 1 a stage failed.
# =============================================================================
set -u
set -o pipefail
HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=/dev/null
. "$HERE/cc-stack-lib.sh"

FROM=F
while [ $# -gt 0 ]; do
  case "$1" in
    --from)   FROM=${2:-F}; shift 2 ;;
    --from=*) FROM=${1#*=}; shift ;;
    *) echo "unknown argument: $1 (use --from F|G|H|I)" >&2; exit 2 ;;
  esac
done
case "$FROM" in F|G|H|I) ;; *) echo "--from expects F, G, H or I" >&2; exit 2 ;; esac

# want <stage> — true when <stage> is at or after --from (single letters, so a
# lexical position comparison is enough).
want() {
  local order="FGHI"
  local x=${order%%$1*}
  local f=${order%%$FROM*}
  [ ${#x} -ge ${#f} ]
}

cc_init_log cc-postinstall

# A minimal precondition check: this half assumes the install half ran.
[ -d "$CC" ] || { echo "no Custom Compiler tree at $CC — run cc-install-stack.sh first" >&2; exit 1; }
[ -d "$PW" ] || { echo "no PrimeWave tree at $PW — run cc-install-stack.sh first" >&2; exit 1; }

# ---------------------------------------------------------------------------
# F. PATCH + DISPLAY CORRECTION
# ---------------------------------------------------------------------------
if want F; then
banner F "patch both trees (1patch -ecc) + display correction"
# `1patch -ecc` is only applied to an unpatched tree: re-running it on a patched
# tree rewrites patch_log.txt and would break the determinism assertion below.
for d in "$CC" "$PW"; do
  if [ -f "$d/patch_log.txt" ]; then
    say "    already patched: $d ($(wc -l < "$d/patch_log.txt") log lines) — skipping 1patch"
  else
    ( cd "$d" && "$PATCH" -ecc "$d" ) >>"$LOG" 2>&1 || fail "1patch failed for $d"
    assert_file "$d/patch_log.txt"
    say "    patched: $d ($(wc -l < "$d/patch_log.txt") log lines)"
  fi
done
assert_eq "customcompiler patch_log md5" "$(md5sum "$CC/patch_log.txt" | cut -d' ' -f1)" "$EXP_CC_PATCH_MD5"
assert_eq "primewave patch_log md5"      "$(md5sum "$PW/patch_log.txt" | cut -d' ' -f1)" "$EXP_PW_PATCH_MD5"

# Display correction — idempotent; the helper verifies both hashes and refuses
# to touch a binary it does not recognise.
bash "$DISPLAY_FIX" >>"$LOG" 2>&1 || fail "display correction failed (see log)"
assert_eq "custom_shell md5 (display fix)" \
  "$(md5sum "$CC/linux64/platform/bin/custom_shell" | cut -d' ' -f1)" "$EXP_SHELL_POST_MD5"
say "    ok   legacy-HAL display correction in place"
pass
fi

# ---------------------------------------------------------------------------
# G. LICENCE
# ---------------------------------------------------------------------------
if want G; then
banner G "licence service + transplant"
# After a WSL restart the daemon is down; start it and wait for 'snpslmd: UP'.
if ! "$LMUTIL" lmstat -a -c 28000@localhost 2>/dev/null | grep -q 'snpslmd: UP'; then
  say "    server down — starting"
  bash "$LIC_SVC" start >>"$LOG" 2>&1 || true
  for _ in $(seq 1 30); do
    "$LMUTIL" lmstat -a -c 28000@localhost 2>/dev/null | grep -q 'snpslmd: UP' && break
    sleep 2
  done
fi
"$LMUTIL" lmstat -a -c 28000@localhost 2>/dev/null | grep -q 'snpslmd: UP' || fail "licence server not up on 28000"
say "    ok   snpslmd UP"
# Installs the durable transplant (canonical file from /opt/synopsys/license/assets).
bash "$APPLY" >>"$LOG" 2>&1 || fail "licence apply failed (see log)"
assert_eq "licence md5" "$(md5sum "$LICENCE" | cut -d' ' -f1)" "$EXP_LICENCE_MD5"
assert_eq "features served" "$("$LMUTIL" lmstat -a -c 28000@localhost 2>/dev/null | grep -c '^Users of')" "$EXP_SERVED"
for f in CustomInfrastructure CustomCompiler CustomDesigner; do
  assert_eq "licence has $f" "$(grep -c "^INCREMENT $f " "$LICENCE")" "1"
done
# A listed feature is not a grant. snpslmd validates the file fingerprint at start, so a
# daemon started on the edited licence lists everything and refuses checkout (-53,147).
# The check must require a POSITIVE answer: a stopped daemon prints neither a grant nor the
# rejection, so looking only for the rejection string would pass vacuously.
lic_grants() {
  local out
  out=$("$LMUTIL" lmdiag -c 28000@localhost CustomInfrastructure 2>&1) || return 1
  printf '%s\n' "$out" | grep -q 'cannot be checked out' && return 1
  printf '%s\n' "$out" | grep -qiE 'floating license|node-locked license' || return 1
  return 0
}
if ! lic_grants; then
  say "    licence lists the feature but does not grant it — restarting the service"
  bash "$LIC_SVC" start >>"$LOG" 2>&1 || true
  lic_grants || fail "CustomInfrastructure is still rejected after a clean restart"
fi
say "    ok   CustomInfrastructure can actually be checked out (lmdiag)"
pass
fi

# ---------------------------------------------------------------------------
# H. TOOL + LICENCE + GUI CHECK
# ---------------------------------------------------------------------------
if want H; then
banner H "tool sanity + licence checkout probe"
export DISPLAY="${DISPLAY:-:0}"
export SNPSLMD_LICENSE_FILE=28000@localhost
export PATH="$CC/bin:$PW/bin:$PATH"
timeout 120 "$CC/bin/custom_compiler" -help >/tmp/cc-help.log 2>&1
assert_eq "custom_compiler -help rc" "$?" "0"
say "    ok   -help prints the product banner"

# With the display correction applied the probe starts, runs the Tcl command and
# exits 0 — so this asserts licensing AND GUI start-up in one shot.
PROBE_LOG=/tmp/cc-probe-$(date +%H%M%S).log
PROBE_OUT=/tmp/cc-probe-$(date +%H%M%S).stdout
timeout 300 "$CC/bin/custom_compiler" -gui true -batch true \
  -command 'puts CC_SMOKE_OK' -log "$PROBE_LOG" >"$PROBE_OUT" 2>&1
probe_rc=$?
say "    probe rc=$probe_rc"
assert_file "$PROBE_LOG"
say "    ok   tool log written ($(wc -l < "$PROBE_LOG") lines)"
# No licence failure may appear. `--` matters: patterns like "-5,147" start with
# a dash and grep would otherwise treat them as options.
for pat in 'FlexNet Licensing checkout error' 'LICENSE-010' '-5,147' '-8,544' '-114,147'; do
  if grep -q -- "$pat" "$PROBE_LOG"; then fail "licence still failing in tool log: '$pat'"; fi
  if [ -s "$PROBE_OUT" ] && grep -q -- "$pat" "$PROBE_OUT"; then fail "licence still failing in stdout: '$pat'"; fi
done
say "    ok   no FlexNet error / LICENSE-010 in tool log or stdout"
grep -q CC_SMOKE_OK "$PROBE_LOG" || fail "Tcl command did not execute (licence checkout failed)"
say "    ok   CC_SMOKE_OK executed — licence checkout succeeded"
assert_eq "probe exit code" "$probe_rc" "0"
say "    ok   process exited cleanly (display correction effective)"
pass
fi

# ---------------------------------------------------------------------------
# I. REGRESSION
# ---------------------------------------------------------------------------
if want I; then
banner I "Fusion Compiler regression"
if [ -f "$FUSION_SMOKE" ]; then
  bash "$FUSION_SMOKE" >>"$LOG" 2>&1 || fail "Fusion smoke test failed (see log)"
  say "    ok   Fusion smoke test PASSED"
else
  say "    skip (no Fusion smoke script found)"
fi
pass
fi

cc_summary
[ "$FAILED" = "0" ] && exit 0 || exit 1
