---
doc: tool
vendor: Synopsys
tool: Common Licensing (SCL)
version: 2026.03_USL_1.0
platform: RHEL 8.10 (WSL2)
status: installed
last-verified: 2026-12-06
---

# Synopsys Common Licensing (SCL) 2026.03_USL_1.0 — Setup

Host-wide facts (RAM, hostid, limits, GUI) live in
[00-host-wsl-rhel8.md](00-host-wsl-rhel8.md). This document covers only this SCL release.
The 2025.03 release that is actually being used for licensing is documented separately in
[synopsys-scl-2025.03.md](synopsys-scl-2025.03.md).

---

## 1. Provenance

Installed from the kit's own, unpatched SCL release shipped inside the Fusion Compiler media:

```text
/home/eda/media/Synopsys_Fusion_Compiler_vX-2025.06_SP3/
  Synopsys Fusion Compiler vX-2025.06 SP3/crack/crack/scl_v2026.03_USL_1.0/
    scl_v2026.03_USL_1.0_common.spf    297,779,200 bytes
    scl_v2026.03_USL_1.0_linux64.spf    55,531,520 bytes
    patched/snpslmd                     16,184,728 bytes
```

Checksums in the shipped `scl_INSTALL_README.txt`:

```text
scl_v2026.03_USL_1.0_common.spf
md5sum: 8de9a70670ba554daa63f6c8e29e1a9f
scl_v2026.03_USL_1.0_linux64.spf
md5sum: b43b4cc4d0bc78d8619f5d6bd07f1746
```

## 2. Install

```bash
cd /tmp/synop-installer-probe
./batch_installer -allprods \
  -source '/home/eda/media/Synopsys_Fusion_Compiler_vX-2025.06_SP3/Synopsys Fusion Compiler vX-2025.06 SP3/crack/crack/scl_v2026.03_USL_1.0' \
  -target /opt/synopsys/tools -platform linux64
```

Observed 2026-12-06: `Installation for 2026.03_USL_1.0 release of product scl has finished
successfully`, rc=0. Result: `/opt/synopsys/tools/scl/2026.03_USL_1.0` (396 MB).

The kit `patched/snpslmd` was installed over the shipped one (stock kept as `snpslmd.orig`):

```bash
B=/opt/synopsys/tools/scl/2026.03_USL_1.0/linux64/bin
cp -p "$B/snpslmd" "$B/snpslmd.orig"
install -m 755 '<kit>/scl_v2026.03_USL_1.0/patched/snpslmd' "$B/snpslmd"
```

| Binary | md5 |
|---|---|
| `$B/snpslmd` (kit-patched) | `c7eb31292a4f251f1a8a1646dad31752` |
| `$B/snpslmd.orig` (stock) | `368abcdb8f0b0d6668e5c39fc2708e2d` |

Both binaries report `FlexNet Licensing version v11.19.7.0 build 294770 x64_linux`, and the
patched file is byte-identical to the stock one except for 10 bytes.

### 2.1 What the 10-byte patch changes

`cmp -l` finds exactly ten differing bytes, all in `.text`:

| File offset | VA | Bytes (stock → patched) | Meaning |
|---|---|---|---|
| 1380497–1380502 | `0x551090` | `41 57 41 56 41 55` → `b8 01 00 00 00 c3` | replaces the function prologue with `mov eax,1; ret` — forces a constant return |
| 1381381 | `0x551405` | `0x08` → `0x01` | one-byte change in the same region |
| 1381977–1381979 | `0x551659` | `0x08`, `0x31 0xc0` → `0x01`, `0x90 0x90` | `xor eax,eax` replaced by two NOPs |

No other byte differs, so the patch can only neutralise a return-value check — it cannot
replace a public key.

## 3. Serving attempt with this release

```bash
B=/opt/synopsys/tools/scl/2026.03_USL_1.0/linux64/bin
$B/lmgrd -c /opt/synopsys/license/synopsys.dat -l /opt/synopsys/license/lmgrd.log -2
$B/lmstat -a -c 27050@localhost
```

Observed: server manager UP, vendor daemon restarts in a loop (`snpslmd exited with status
255`), log showing `The SSS features are garbled` on the first attempt and then immediate
exits. This release also emits the newer USL licensing markers:

```text
(snpslmd) INFO: Pooling on VENDOR_STRING is Disabled (to enable, set SCL_POOL_VS=1)
(snpslmd) [USL_INFO] USL Service not set
(snpslmd) Synopsys Corporate Licensing (SCL) Release: version SCL_2026.03_USL_1.0
```

Because the generation does not match the 2020-era license generator used by the kit, the
2025.03 release in [synopsys-scl-2025.03.md](synopsys-scl-2025.03.md) is the one bound to the
license instead.

## 4. Rollback

```bash
rm -rf /opt/synopsys/tools/scl/2026.03_USL_1.0
```

## 5. Change log

| Date | Change |
|---|---|
| 2026-12-06 | SCL 2026.03_USL_1.0 installed via Synopsys Installer 5.9 (rc=0); kit `snpslmd` installed over stock (`snpslmd.orig` kept); daemon byte-diff analysed (10 bytes) |
| 2026-12-06 | Serving attempt failed: vendor daemon exits 255 (`SSS features are garbled`); licensing switched to SCL 2025.03 |
