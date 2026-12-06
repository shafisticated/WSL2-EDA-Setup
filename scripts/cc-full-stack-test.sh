#!/usr/bin/env bash
# =============================================================================
# cc-full-stack-test.sh — wrapper: install half + post-install half
# =============================================================================
#
# The stack is two scripts so that re-verification is cheap:
#
#   scripts/cc-install-stack.sh      stages A–E   ~30 min  (media → installer →
#                                                          text install, both products)
#   scripts/cc-postinstall-stack.sh  stages F–I   ~1 min   (ECC patch + display
#                                                          correction → licence →
#                                                          tool/GUI check → Fusion)
#
# This wrapper runs them in order and reports one combined result. It exists so
# the common case ("prove the whole thing") is one command, while the rare case
# ("I changed the licence, re-check only that") stays fast.
#
# Usage:
#   bash scripts/cc-full-stack-test.sh                # A→I (destructive: reinstalls)
#   bash scripts/cc-full-stack-test.sh --install-only # A→E
#   bash scripts/cc-full-stack-test.sh --post-only    # F→I (no reinstall)
#   bash scripts/cc-full-stack-test.sh --preflight    # stage A only (changes nothing)
#   bash scripts/cc-full-stack-test.sh --from G       # A, then G→I
#
# Exit: 0 when every executed half passed, 1 otherwise.
# =============================================================================
set -u
set -o pipefail
HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
INSTALL="$HERE/cc-install-stack.sh"
POST="$HERE/cc-postinstall-stack.sh"

MODE=both            # both | install | post
INSTALL_ARGS=()      # forwarded to the install half
POST_ARGS=()         # forwarded to the post-install half

while [ $# -gt 0 ]; do
  case "$1" in
    --install-only) MODE=install; shift ;;
    --post-only)    MODE=post; shift ;;
    --preflight)    MODE=install; INSTALL_ARGS+=("--preflight"); shift ;;
    --from)         POST_ARGS+=("--from" "${2:-F}"); shift 2 ;;
    --from=*)       POST_ARGS+=("--from=${1#*=}"); shift ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

rc=0
start=$SECONDS

# --- install half -----------------------------------------------------------
if [ "$MODE" = "both" ] || [ "$MODE" = "install" ]; then
  echo
  echo "### install half — $(date '+%H:%M:%S')"
  # NOTE: an empty array must not be expanded as "${arr[@]:-}" — that yields one
  # empty argument, which the halves would reject as an unknown option.
  if [ ${#INSTALL_ARGS[@]} -gt 0 ]; then
    bash "$INSTALL" "${INSTALL_ARGS[@]}" || rc=1
  else
    bash "$INSTALL" || rc=1
  fi
  # If the install failed there is no point running the post-install half.
  [ "$rc" = "0" ] || { echo "### install half FAILED — skipping post-install"; exit 1; }
fi

# --- post-install half ------------------------------------------------------
if [ "$MODE" = "both" ] || [ "$MODE" = "post" ]; then
  echo
  echo "### post-install half — $(date '+%H:%M:%S')"
  if [ ${#POST_ARGS[@]} -gt 0 ]; then
    bash "$POST" "${POST_ARGS[@]}" || rc=1
  else
    bash "$POST" || rc=1
  fi
fi

# --- combined verdict -------------------------------------------------------
printf '\n### total elapsed: %ds\n' $(( SECONDS - start ))
if [ "$rc" = "0" ]; then
  echo "### RESULT: FULL STACK PASSED"
else
  echo "### RESULT: FAILED (see the failing half's summary above)"
fi
exit "$rc"
