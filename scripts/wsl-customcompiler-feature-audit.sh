#!/usr/bin/env bash
# Where (if anywhere) does 'CustomInfrastructure' appear on this host?
set -u
echo "== licence files on the host"
ls -l /opt/synopsys/license/ 2>/dev/null
echo
for f in /opt/synopsys/license/*.dat; do
  [ -f "$f" ] || continue
  n=$(grep -c '^INCREMENT CustomInfrastructure' "$f" 2>/dev/null || echo 0)
  printf '%-55s CustomInfrastructure lines: %s  total INCREMENTs: %s\n' \
    "$f" "$n" "$(grep -c '^INCREMENT' "$f" 2>/dev/null || echo 0)"
done

echo
echo "== kit licence files"
find /home/eda/media -maxdepth 8 -name '*.dat' 2>/dev/null | while read -r f; do
  printf '%-70s CustomInfra:%s INCR:%s\n' "$f" \
    "$(grep -c '^INCREMENT CustomInfrastructure' "$f" 2>/dev/null || echo 0)" \
    "$(grep -c '^INCREMENT' "$f" 2>/dev/null || echo 0)"
done

echo
echo "== .src feature lists mentioning CustomInfrastructure"
find /home/eda/media -maxdepth 8 -name '*.src' 2>/dev/null | while read -r f; do
  printf '%-70s hits:%s\n' "$f" "$(grep -c 'CustomInfrastructure' "$f" 2>/dev/null || echo 0)"
done

echo
echo "== live daemon: is the feature served at all?"
/opt/synopsys/tools/scl/2025.03/linux64/bin/lmstat -a -c 28000@localhost 2>/dev/null \
  | grep -i 'CustomInfrastructure' | head -5 || echo "(not in lmstat output)"
