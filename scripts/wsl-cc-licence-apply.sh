#!/usr/bin/env bash
# wsl-cc-licence-apply.sh — apply (or remove) the Custom Compiler licence feature transplant.
#
# Why: the served scl2025 licence carries 2870 features but not the ones Custom Compiler needs
# (CustomInfrastructure / CustomCompiler / CustomDesigner). The ocad kit's scl_keygen.exe can
# sign those features, and the ECC-patched tool accepts those signatures — but its own daemon
# rejects the generated file ("The SSS features are garbled"). So the signed feature blocks are
# appended to the *working* licence, whose SSS the running daemon already accepts.
#
# Usage:
#   bash scripts/wsl-cc-licence-apply.sh                 # apply
#   bash scripts/wsl-cc-licence-apply.sh --restore       # revert to the stock licence
#   bash scripts/wsl-cc-licence-apply.sh --verify        # show state only
#
# Source of the signed blocks: the fix.bat-processed licence produced by the kit's keygen.
set -u
A=/opt/synopsys/license/assets                          # durable artefacts (see MANIFEST.txt there)
SIGNED=${SIGNED:-$A/synlic.signed.dat}                  # keygen output after fix.bat
CANON=${CANON:-$A/scl2025-with-cc.dat}                  # exact file recorded in the host ledger
[ -f "$SIGNED" ] || SIGNED=/mnt/e/Personal/WSL-EDA-Setup/tmp/synlic/Synopsys.signed.dat
[ -f "$CANON" ]  || CANON=/mnt/e/Personal/WSL-EDA-Setup/tmp/cc-display-license.dat
L=/opt/synopsys/license/scl2025.dat
BAK=$L.bak-orig
[ -f "$A/scl2025-stock.dat" ] && BAK=$A/scl2025-stock.dat   # durable stock copy preferred
LM=/opt/synopsys/tools/scl/2025.03/linux64/bin
FEATURES=(CustomInfrastructure CustomCompiler CustomDesigner)

served() { "$LM/lmstat" -a -c 28000@localhost 2>/dev/null | grep -c '^Users of'; }
up()     { "$LM/lmstat" -a -c 28000@localhost 2>/dev/null | grep -q 'snpslmd: UP'; }

case "${1:-}" in
  --verify)
    echo "licence md5 : $(md5sum "$L" | awk '{print $1}')"
    echo "features    : $(grep -c '^INCREMENT' "$L")"
    for f in "${FEATURES[@]}"; do printf '  %-22s %s\n' "$f" "$(grep -c "^INCREMENT $f " "$L")"; done
    up && echo "daemon      : snpslmd UP, serving $(served) features" || echo "daemon      : DOWN"
    exit 0
    ;;
  --restore)
    [ -f "$BAK" ] || { echo "no backup at $BAK" >&2; exit 1; }
    cp -p "$BAK" "$L" && chmod 644 "$L"
    "$LM/lmutil" lmreread -c 28000@localhost 2>&1 | tail -1
    sleep 3
    echo "restored md5 $(md5sum "$L" | awk '{print $1}'), serving $(served) features"
    exit 0
    ;;
  "") ;;
  *) echo "usage: $0 [--restore|--verify]" >&2; exit 2 ;;
esac

[ -f "$SIGNED" ] || { echo "signed licence not found: $SIGNED" >&2; exit 1; }
[ -f "$BAK" ]    || { echo "no backup at $BAK — refusing to modify" >&2; exit 1; }

# Preferred path: install the canonical file, whose md5 is the one recorded in the host ledger.
# Fallback: append the signed blocks (same features, different byte layout => different md5).
if [ -f "$CANON" ]; then
  echo "== installing canonical transplanted licence ($CANON)"
  cp -f "$CANON" "$L" && chmod 644 "$L"
  "$LM/lmutil" lmreread -c 28000@localhost 2>&1 | tail -1
  sleep 3
  up || { echo "daemon down — restoring stock licence" >&2; cp -p "$BAK" "$L"; "$LM/lmutil" lmreread -c 28000@localhost >/dev/null 2>&1; exit 1; }
  echo "md5: $(md5sum "$L" | awk '{print $1}')  (ledger: 6230d94e381fa4163e195e4ca4425e5a)"
  echo "features: $(grep -c '^INCREMENT' "$L"), serving $(served)"
  exit 0
fi

echo "== before: $(grep -c '^INCREMENT' "$L") features, serving $(served)"
for f in "${FEATURES[@]}"; do
  if grep -q "^INCREMENT $f " "$L"; then echo "  $f already present"; continue; fi
  blk=$(tr -d '\r' < "$SIGNED" | awk -v f="$f" '$0 ~ "^INCREMENT "f" " {p=1} p{print; if ($0 !~ /\\$/) exit}')
  if [ -z "$blk" ]; then echo "  $f: not found in $SIGNED — skipped" >&2; continue; fi
  printf '%s\n' "$blk" >> "$L"
  echo "  appended $f ($(printf '%s\n' "$blk" | wc -l) lines, SIGN=$(printf '%s\n' "$blk" | grep -c 'SIGN='))"
done
chmod 644 "$L"

echo "== re-read"
"$LM/lmutil" lmreread -c 28000@localhost 2>&1 | tail -1
sleep 3
up || { echo "daemon is down after re-read — restoring" >&2; cp -p "$BAK" "$L"; "$LM/lmutil" lmreread -c 28000@localhost >/dev/null 2>&1; exit 1; }
echo "== after: $(grep -c '^INCREMENT' "$L") features, serving $(served)"
for f in "${FEATURES[@]}"; do printf '  %-22s %s\n' "$f" "$(grep -c "^INCREMENT $f " "$L")"; done

echo
echo "== rollback when finished: bash $0 --restore"
