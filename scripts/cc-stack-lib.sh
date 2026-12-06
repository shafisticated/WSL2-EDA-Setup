#!/usr/bin/env bash
# =============================================================================
# cc-stack-lib.sh — shared library for the Custom Compiler install/post-install
#                   stack scripts.
# =============================================================================
#
# This file is SOURCED, never executed. It provides:
#   * the constants (paths + expected hashes/counts) so both halves agree,
#   * tiny logging/assertion helpers so the stage code reads like a checklist,
#   * the per-stage summary printer.
#
# Splitting the stack in two (install / post-install) exists for one reason:
# the install half takes ~30 minutes (Stage E alone ~25), the post-install half
# ~1 minute. Re-verifying after a small change must not cost 30 minutes, so the
# halves are separately runnable and the wrapper composes them.
#
# CONVENTIONS
#   * Every stage begins with banner <LETTER> "<title>" and ends with pass/fail.
#   * fail() is fatal: it prints the summary and exits 1. A broken assumption in
#     an early stage must not be masked by a later one.
#   * Assertions print "ok ..." when they hold; the absence of an "ok" line means
#     the stage did not verify that fact (never read silence as success).
# =============================================================================

# ---------------------------------------------------------------------------
# Paths — single source of truth for both halves.
# ---------------------------------------------------------------------------
MEDIA_ROOT='/mnt/d/Downloads/Synopsys_Custom_Compiler_vV-2023.12_SP1/Synopsys Custom Compiler vV-2023.12 SP1 Linux'
MEDIA_CRACK="$MEDIA_ROOT/Crack"
REPO=/mnt/e/Personal/WSL-EDA-Setup
STAGE=/home/eda/media/cc-full              # one source dir holding BOTH products
INSTALLER_DIR=/home/eda/synopsys/installer # where the vendor .run installs itself
TREE=/opt/synopsys/tools                   # high-level target (never the product dir)
CC=$TREE/customcompiler/V-2023.12-SP1
PW=$TREE/primewave/V-2023.12-SP1
OCAD_KIT=/home/eda/media/ocad-kit          # extracted ocad toolkit (ECC patcher lives here)
PATCH=$OCAD_KIT/ocad/bin/1patch            # v0.3 — the build that understands -ecc
DISPLAY_FIX=$REPO/scripts/wsl-cc-display-fix.sh
APPLY=$REPO/scripts/wsl-cc-licence-apply.sh
FUSION_SMOKE=$REPO/scripts/wsl-scl-smoke-test.sh
LIC_SVC=$REPO/scripts/wsl-scl-license-server.sh
LMUTIL=/opt/synopsys/tools/scl/2025.03/linux64/bin/lmutil
LICENCE=/opt/synopsys/license/scl2025.dat

# ---------------------------------------------------------------------------
# Expected values — the assertions. These are the recorded, verified numbers;
# if a run disagrees with one, either the inputs changed or the chain broke.
# ---------------------------------------------------------------------------
EXP_RUN_MD5=5fe916d37eecc7d86f1faab7e51c6106
EXP_RUN_SHA256=74569850d4fc48eb649e3ccf7de6d8178c8feebf37e551b261c15123617cb44a
EXP_CC_COMMON_MD5=12c8c438d1586820c350fc8b18b2f48e
EXP_CC_P00_MD5=43ad6eefced3e5d68f9ad88f3a66e5eb
EXP_CC_P01_MD5=27f96e85b64b1c4f1dce80ee4340fa16
EXP_PW_CRC=(4210269261 3680795614 3638888720 138989674 2114172741)
EXP_CC_PATCH_MD5=c28761a78bc55d018e0de8b47d9d4bfa
EXP_PW_PATCH_MD5=ef0d9e0f748ca7fdc75cf4464e3a356b
EXP_SHELL_PRE_MD5=02175626fcf4475b6654ed92c35a69f6   # fresh install + 1patch -ecc
EXP_SHELL_POST_MD5=58dd234aba64fb0c6408d7990ef43879  # + legacy-HAL display correction
EXP_LICENCE_MD5=6230d94e381fa4163e195e4ca4425e5a     # transplanted licence (ledger §9.1)
EXP_SERVED=2873                                      # features after transplant

# ---------------------------------------------------------------------------
# State used by the helpers.
# ---------------------------------------------------------------------------
STAGE_NAME=""
STAGE_START=0
declare -a RESULTS=()
FAILED=0
LOG=""

# cc_init_log <name> — create the run log for this half.
cc_init_log() {
  LOG=/tmp/${1}-$(date +%Y%m%d-%H%M%S).log
  : > "$LOG"
}

say()    { printf '%s\n' "$*" | tee -a "$LOG"; }
banner() {
  say ""
  say "=============================================================="
  say "  STAGE $1  —  $2"
  say "=============================================================="
  STAGE_NAME="$1"; STAGE_START=$SECONDS
}
pass() {
  local secs=$(( SECONDS - STAGE_START ))
  say "  [PASS] stage $STAGE_NAME  (${secs}s)"
  RESULTS+=("$STAGE_NAME|PASS|$secs")
}
fail() {
  local secs=$(( SECONDS - STAGE_START ))
  say "  [FAIL] stage $STAGE_NAME: $*"
  RESULTS+=("$STAGE_NAME|FAIL|$secs")
  FAILED=1
  cc_summary
  exit 1
}
# assert_eq <label> <actual> <expected>
assert_eq() {
  if [ "$2" = "$3" ]; then say "    ok   $1 = $2"; else fail "$1: got '$2', expected '$3'"; fi
}
# assert_file <path> — exists and is non-empty.
assert_file() { [ -s "$1" ] || fail "missing or empty: $1"; }
# assert_ge <label> <actual> <minimum> — numeric comparison (tree size in MB).
assert_ge() {
  [ "${2:-0}" -ge "$3" ] && say "    ok   $1 = $2 (>= $3)" || fail "$1: $2 < $3"
}
# cc_summary — per-stage table + verdict, printed on success and on failure.
cc_summary() {
  say ""
  say "=============================================================="
  say "  SUMMARY"
  say "=============================================================="
  for r in "${RESULTS[@]:-}"; do
    IFS='|' read -r n s t <<< "$r"
    printf '  %-6s %-5s %ss\n' "$n" "$s" "$t" | tee -a "$LOG"
  done
  say ""
  if [ "$FAILED" = "0" ]; then say "  RESULT: PASSED"; else say "  RESULT: FAILED at stage $STAGE_NAME"; fi
  say "  log: $LOG"
}
