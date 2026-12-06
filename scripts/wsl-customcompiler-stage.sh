#!/usr/bin/env bash
# Stage Synopsys Custom Compiler V-2023.12-SP1 from 9p to ext4, verify CRC; preserve installer-managed split parts.
set -u
SRC='/mnt/d/Downloads/Synopsys_Custom_Compiler_vV-2023.12_SP1/Synopsys Custom Compiler vV-2023.12 SP1 Linux'
DST=/home/eda/media/customcompiler-V-2023.12-SP1

mkdir -p "$DST" || exit 1

FILES=(
  checksum_info.txt
  customcompiler_INSTALL_README.txt
  customcompiler_vV-2023.12-SP1_common.spf
  customcompiler_vV-2023.12-SP1_linux64.spf.part00
  customcompiler_vV-2023.12-SP1_linux64.spf.part01
)

echo "== copying (9p -> ext4)"
for f in "${FILES[@]}"; do
  if [ -f "$DST/$f" ] && [ "$(stat -c %s "$DST/$f")" = "$(stat -c %s "$SRC/$f")" ]; then
    echo "  present: $f"
    continue
  fi
  cp -f "$SRC/$f" "$DST/$f" || { echo "COPY FAILED: $f"; exit 1; }
  echo "  copied: $f ($(stat -c %s "$DST/$f") bytes)"
done

echo
echo "== CRC verification (cksum, compare to checksum_info.txt)"
cd "$DST" || exit 1
failed=0
verified=0
while IFS=$'\t' read -r crc size name; do
  case "${crc:-}" in ''|CRC|-----*) continue;; esac
  name=$(printf '%s' "$name" | tr -d '\r')
  [ -f "$name" ] || { echo "  SKIP (not staged): $name"; continue; }
  got_crc=$(cksum "$name" | awk '{print $1}')
  got_size=$(stat -c %s "$name")
  if [ "$got_crc" = "$crc" ] && [ "$got_size" = "$size" ]; then
    echo "  OK    $name"
    verified=$((verified + 1))
  else
    echo "  MISMATCH $name  crc $got_crc vs $crc , size $got_size vs $size"
    failed=1
  fi
done < checksum_info.txt

if [ "$failed" -ne 0 ] || [ "$verified" -ne 4 ]; then
  echo "error: expected four verified Custom Compiler files" >&2
  exit 1
fi

# Each split part has its own header; the vendor installer assembles them.
if [ -e customcompiler_vV-2023.12-SP1_linux64.spf ]; then
  echo "error: unverified joined platform SPF exists; inspect it before installation" >&2
  exit 1
fi

echo "== staging complete: $DST"
df -h "$DST" | tail -1
