#!/usr/bin/env bash
# Reapply the documented legacy-HAL display correction to custom_shell.
#
# Why: Custom Compiler initialises udev callbacks but leaves the legacy HAL/D-Bus
# table empty; the call at virtual address 0x13e49610 dereferences a null callback
# and the process dies before the main window ("get display error" / SIGSEGV at 0).
# Making that query return its failure result (xor eax,eax; ret) lets the app fall
# back cleanly and the GUI opens. Documented in the tool doc, "Confirmed legacy
# HAL crash and display correction".
#
# VA 0x13e49610 -> file offset 0x13a49610 (ELF program-header translation).
set -u
BIN=/opt/synopsys/tools/customcompiler/V-2023.12-SP1/linux64/platform/bin/custom_shell
ORIG_MD5=02175626fcf4475b6654ed92c35a69f6     # fresh install + 1patch -ecc
PATCH_MD5=58dd234aba64fb0c6408d7990ef43879    # after the correction
OFF=$((0x13a49610))
KEEP=/home/eda/media/cc-hal-guard

cur=$(md5sum "$BIN" | cut -d' ' -f1)
echo "current md5 : $cur"

if [ "$cur" = "$PATCH_MD5" ]; then
  echo "already patched — nothing to do"
  exit 0
fi
if [ "$cur" != "$ORIG_MD5" ]; then
  echo "unexpected binary (expected $ORIG_MD5 or $PATCH_MD5) — refusing to patch" >&2
  exit 1
fi

# Keep the pristine copy so the correction can always be undone.
mkdir -p "$KEEP" || exit 1
cp -p "$BIN" "$KEEP/custom_shell.original"

# Verify the bytes we expect, then write the three-byte patch.
before=$(dd if="$BIN" bs=1 skip=$OFF count=3 2>/dev/null | od -An -tx1 | tr -d ' \n')
echo "bytes @0x$(printf '%x' $OFF): $before (expect 554889)"
[ "$before" = "554889" ] || { echo "unexpected bytes — aborting" >&2; exit 1; }
printf '\x31\xc0\xc3' | dd of="$BIN" bs=1 seek=$OFF conv=notrunc status=none || exit 1
after=$(dd if="$BIN" bs=1 skip=$OFF count=3 2>/dev/null | od -An -tx1 | tr -d ' \n')
echo "wrote  : $after (expect 31c0c3)"

new=$(md5sum "$BIN" | cut -d' ' -f1)
echo "new md5     : $new"
[ "$new" = "$PATCH_MD5" ] || { echo "md5 mismatch after patch" >&2; exit 1; }
echo "OK  custom_shell patched; original kept at $KEEP/custom_shell.original"
