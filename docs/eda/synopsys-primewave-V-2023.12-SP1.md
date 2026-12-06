---
doc: tool
vendor: Synopsys
tool: PrimeWave Design Environment
version: V-2023.12-SP1
platform: RHEL 8.10 (WSL2)
status: installed
last-verified: 2026-12-06
---

# Synopsys PrimeWave V-2023.12-SP1 — Setup

Installed as the required companion to Custom Compiler — the vendor readme states the two
"are complementary packages and their versions should generally match exactly … recommended to
install both together", and that Custom Compiler uses `$PATH` to find PrimeWave.

Host-wide facts: [00-host-wsl-rhel8.md](00-host-wsl-rhel8.md). Custom Compiler:
[synopsys-custom-compiler-V-2023.12-SP1.md](synopsys-custom-compiler-V-2023.12-SP1.md).

## 1. Media and verification

Source `D:\Downloads\Synopsys_Custom_Compiler_vV-2023.12_SP1\…`, staged to
`/home/eda/media/primewave-V-2023.12-SP1`, then consolidated into `/home/eda/media/cc-full`
for a single dual-product install.

| File | Size | cksum |
|---|---|---|
| `primewave_vV-2023.12-SP1_common.spf.part00` | 1,147,142,305 | `4210269261` ✅ |
| `primewave_vV-2023.12-SP1_common.spf.part01` | 1,146,454,081 | `3680795614` ✅ |
| `primewave_vV-2023.12-SP1_linux64.spf.part00` | 1,972,371,618 | `3638888720` ✅ |
| `primewave_vV-2023.12-SP1_linux64.spf.part01` | 1,972,371,521 | `138989674` ✅ |
| `primewave_vV-2023.12-SP1_linux64.spf.part02` | 1,971,929,154 | `2114172741` ✅ |

The installer combines the `.partNN` files itself (same rule as Custom Compiler §2.1).

## 2. Install

Same batch invocation as Custom Compiler, with a source directory containing both products:

```bash
cd /tmp/synop-installer-probe
./batch_installer -allprods -source /home/eda/media/cc-full \
  -target /opt/synopsys/tools -platform linux64
```

Observed: `INFO: Installation for V-2023.12-SP1 release of product primewave has finished
successfully.` → `/opt/synopsys/tools/primewave/V-2023.12-SP1`, **24 GB**.

## 3. Patch

Media readme (`ocad_1patch_V0.3`): `1patch -ecc <toolsPath>` for any lmgrd > 11.13.

```bash
/home/eda/media/ocad-kit/ocad/bin/1patch -ecc /opt/synopsys/tools/primewave/V-2023.12-SP1
```

Observed: `Total search 212494 files. Total 59 file are changed.` → `rc=0`, revert log
`patch_log.txt` (67 lines, md5 `ef0d9e0f748ca7fdc75cf4464e3a356b`).

## 4. Environment

Per the vendor readme, both product `bin` directories belong on `PATH`:

```bash
export PATH=/opt/synopsys/tools/customcompiler/V-2023.12-SP1/bin:$PATH
export PATH=/opt/synopsys/tools/primewave/V-2023.12-SP1/bin:$PATH
export SNPSLMD_LICENSE_FILE=<port>@<host>
export DISPLAY=:0
```

## 5. Status

`installed` — not yet launched. It shares the Custom Compiler licence situation: the tool asks
for `CustomInfrastructure`, which the available licence service still rejects
(Custom Compiler doc §5.2/§5.3).

## 6. Change log

| Date | Change |
|---|---|
| 2026-12-06 | Media staged (5 parts, cksum 5/5 OK) and installed with Custom Compiler in one run → `/opt/synopsys/tools/primewave/V-2023.12-SP1` (24 GB) |
| 2026-12-06 | Patched with the media's `1patch -ecc` (59 files, `rc=0`); `PATH` requirement recorded |
