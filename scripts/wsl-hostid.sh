#!/usr/bin/env bash
# Print the license hostid candidates for this WSL2 guest.
# Node-locked FlexLM licenses bind to a MAC value; in mirrored networking mode the
# guest sees the Windows adapters' permanent MACs.
set -u

echo "== adapters (up, non-loopback)"
ip -br link | awk '$2=="UP" && $1!="lo" && $1!="loopback0" {print $1, $3}'

echo "== default-route adapter"
DEV=$(ip -4 route | awk '/^default/{print $5; exit}')
if [ -n "${DEV:-}" ]; then
  MAC=$(cat "/sys/class/net/$DEV/address")
  echo "$DEV $MAC"
  echo
  echo "== FlexLM hostid candidates"
  echo "  MAC (colons stripped): $(echo "$MAC" | tr -d ':')"
  echo "  MAC (dash form):       $(echo "$MAC" | tr ':' '-')"
  echo "  hostname:              $(hostname)"
  echo "  FQDN:                  $(hostname -f 2>/dev/null || hostname)"
else
  echo "(no default route; run 'ip -4 route')"
fi

echo
echo "== all adapters with MACs (interface names shuffle between boots)"
for p in /sys/class/net/*/address; do
  n=$(echo "$p" | awk -F/ '{print $(NF-1)}')
  echo "$n=$(cat "$p")"
done
