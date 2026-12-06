#!/usr/bin/env bash
# verify-ledger.sh — check that the host still matches docs/eda/00-host-wsl-rhel8.md §9.
#
# The §9.1 table is the single source of truth: every managed file with its md5.
# This script parses that table, re-hashes the live files, and reports drift.
#
# Usage:
#   bash scripts/verify-ledger.sh [path-to-host-doc]
#
# Exit codes: 0 = ledger matches, 1 = drift/missing/invariant failure, 2 = bad input.
set -u

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd) || exit 2
DOC="${1:-$SCRIPT_DIR/../docs/eda/00-host-wsl-rhel8.md}"

if [ ! -r "$DOC" ]; then
  echo "error: cannot read ledger doc: $DOC" >&2
  exit 2
fi

# Map a Windows path from the ledger (C:\Users\...) to its WSL mount path.
to_host_path() {
  case "$1" in
    [A-Za-z]:\\*)
      drive=$(printf '%s' "${1:0:1}" | tr 'A-Z' 'a-z')
      rest=${1:3}
      printf '/mnt/%s/%s\n' "$drive" "$(printf '%s' "$rest" | tr '\\' '/')"
      ;;
    *)
      printf '%s\n' "$1"
      ;;
  esac
}

rc=0
checked=0

echo "== §9.1 managed files"
while IFS=$'\t' read -r path hash; do
  [ -n "${path:-}" ] || continue
  checked=$((checked + 1))
  real=$(to_host_path "$path")

  if [ ! -f "$real" ]; then
    printf 'MISSING  %s\n         expected %s\n' "$path" "$real"
    rc=1
    continue
  fi

  actual=$(md5sum "$real" | awk '{print $1}')
  if [ "$actual" = "$hash" ]; then
    printf 'OK       %s\n' "$path"
  else
    printf 'DRIFT    %s\n         ledger %s\n         actual %s\n' "$path" "$hash" "$actual"
    rc=1
  fi
done < <(sed -n -e 's/\r$//' -e '/^### 9\.1/,/^### /p' "$DOC" \
         | sed -n 's/^| `\([^`]*\)`.*`\([0-9a-f]\{32\}\)` |$/\1\t\2/p')

if [ "$checked" -eq 0 ]; then
  echo "error: no ledger rows parsed from $DOC" >&2
  exit 2
fi

echo
echo "== invariants"

if ! units=$(systemctl list-unit-files 'wsl-flexlm*' --no-legend 2>/dev/null); then
  echo "ERROR    could not check wsl-flexlm* unit files"
  rc=1
elif [ -z "$units" ]; then
  echo "OK       no wsl-flexlm* units"
else
  echo "DRIFT    wsl-flexlm* unit files present"
  printf '%s\n' "$units"
  rc=1
fi

want_map=$(sed -n 's/^vm\.max_map_count *= *\([0-9]*\).*/\1/p' /etc/sysctl.d/99-eda.conf 2>/dev/null | head -1)
live_map=$(sysctl -n vm.max_map_count 2>/dev/null || echo "?")
if [ -n "${want_map:-}" ] && [ "$live_map" = "$want_map" ]; then
  echo "OK       vm.max_map_count=$live_map (matches 99-eda.conf)"
else
  echo "DRIFT    vm.max_map_count live=$live_map, conf=${want_map:-missing}"
  rc=1
fi

for d in /opt/synopsys /tools; do
  if [ -d "$d" ]; then
    owner=$(stat -c '%U' "$d")
    if [ "$owner" = "eda" ]; then
      echo "OK       $d owned by eda"
    else
      echo "DRIFT    $d owned by $owner (expected eda)"
      rc=1
    fi
  else
    echo "DRIFT    $d is missing"
    rc=1
  fi
done

dev=$(ip -4 route 2>/dev/null | awk '/^default/{print $5; exit}')
if [ -n "${dev:-}" ]; then
  echo "INFO     license hostid candidate: $(cat "/sys/class/net/$dev/address" | tr -d ':') on $dev"
else
  echo "DRIFT    no default route — networking is down"
  rc=1
fi

echo
if [ "$rc" -eq 0 ]; then
  echo "RESULT   ledger matches ($checked files)"
else
  echo "RESULT   drift detected — update §9 or restore the files"
fi
exit "$rc"
