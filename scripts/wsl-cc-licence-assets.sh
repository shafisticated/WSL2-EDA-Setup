#!/usr/bin/env bash
# Persist the Custom Compiler licence artefacts to a durable, documented location.
set -u
A=/opt/synopsys/license/assets
R=/mnt/e/Personal/WSL-EDA-Setup/tmp
mkdir -p "$A" || exit 1

echo "== copy artefacts"
cp -f "$R/cc-display-license.dat"      "$A/scl2025-with-cc.dat"     || exit 1
cp -f "$R/cc-display-original.dat"     "$A/scl2025-stock.dat"       || exit 1
cp -f "$R/synlic/Synopsys.signed.dat"  "$A/synlic.signed.dat"       || exit 1
mkdir -p "$A/keygen"
cp -f "$R/synlic/Synopsys.src"         "$A/keygen/Synopsys.src"     || exit 1
cp -f "$R/synlic/setting.ini"          "$A/keygen/setting.ini"      || exit 1
cp -f "$R/synlic/fix.bat"              "$A/keygen/fix.bat"          || exit 1
chmod 644 "$A"/*.dat "$A"/keygen/*

echo
echo "== hashes"
( cd "$A" && md5sum *.dat keygen/* ) | tee "$A/MANIFEST.txt"
{
  echo "# Custom Compiler licence artefacts (durable copy)"
  echo "# created 2026-12-06; source was repository tmp/"
  echo "#"
  echo "# scl2025-with-cc.dat : the licence in service (2873 features; + CustomInfrastructure,"
  echo "#                        CustomCompiler, CustomDesigner). md5 is the value in host ledger 9.1."
  echo "# scl2025-stock.dat   : the stock scl2025 licence (2870 features, no CC features)."
  echo "# synlic.signed.dat   : ocad keygen output after fix.bat (source of the signed blocks)."
  echo "# keygen/             : inputs needed to regenerate that output from scratch."
} >> "$A/MANIFEST.txt"

echo
echo "== verify counts"
for f in scl2025-with-cc.dat scl2025-stock.dat synlic.signed.dat; do
  printf '%-24s %s features\n' "$f" "$(grep -c '^INCREMENT' "$A/$f")"
done
for f in CustomInfrastructure CustomCompiler CustomDesigner; do
  printf '  %-22s %s\n' "$f" "$(grep -c "^INCREMENT $f " "$A/scl2025-with-cc.dat")"
done
echo
ls -l "$A" "$A/keygen"
du -sh "$A"
