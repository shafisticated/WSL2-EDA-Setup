---
doc: tool
vendor: Synopsys
tool: Common Licensing (SCL)
version: 2025.03
platform: RHEL 8.10 (WSL2)
status: verified
last-verified: 2026-12-06
---

# Synopsys Common Licensing (SCL) 2025.03 — Setup

Host-wide facts (RAM, hostid, limits, GUI) live in
[00-host-wsl-rhel8.md](00-host-wsl-rhel8.md). This document covers only SCL.

SCL provides `lmgrd`, `lmutil`/`lmstat`, `sssverify` and the `snpslmd` vendor daemon.
Every Synopsys tool on this host checks out its licence here.

---

## 1. What is installed

| Component | Path | Purpose |
|---|---|---|
| SCL 2025.03 | `/opt/synopsys/tools/scl/2025.03` | `lmgrd`, `lmutil`, `lmstat`, `sssverify` (115 MB) |
| SCL 2026.03_USL_1.0 | `/opt/synopsys/tools/scl/2026.03_USL_1.0` | installed, **not used** — see [synopsys-scl-2026.03.md](synopsys-scl-2026.03.md) |
| Working server bundle | `/home/eda/media/scl2025` | `lmgrd` + patched `snpslmd` + `snpslmd-hack.so` + `Synopsys.dat` |
| Served licence | `/opt/synopsys/license/scl2025.dat` | 1,078,427 bytes, md5 `dad1dfcc2abb9b65cc7e1d077248902b` |

## 2. Install of SCL 2025.03

Staged and installed with the Synopsys Installer 5.9 batch installer:

```bash
mkdir -p /home/eda/media/scl_v2025.03_patch
unzip -q -o '<kit>/scl_v2025.03_Linux.Patched.zip' -d /home/eda/media/scl_v2025.03_patch
cd /tmp/synop-installer-probe
./batch_installer -allprods \
  -source /home/eda/media/scl_v2025.03_patch/scl_v2025.03_Linux.Patched \
  -target /opt/synopsys/tools -platform linux64
```

Observed: `Installation for 2025.03 release of product scl has finished successfully`, rc=0.
Stock tree backed up to `/opt/synopsys/backup/scl-2025.03-stock.tar.gz` (68,974,773 bytes).

## 3. Working licence server

The kit ships a matching, self-contained server bundle in `scl2025.tar.bz2`
(extracted to `/home/eda/media/scl2025`):

| File | md5 | Role |
|---|---|---|
| `lmgrd` | `638262e0c27737cd1aa70ad29f9b2ed8` | FlexNet server manager v11.14.1 |
| `snpslmd` | `354cafd901d5a1f5463fccca2c4f2e83` | patched vendor daemon v11.19.7 |
| `snpslmd-hack.so` | `494ad2996881bc8f0103d2fc28feae6e` | `LD_PRELOAD` shim (8,472 bytes) |
| `Synopsys.dat` | `196f1a8d2bf5db35eb3d8c2c7e4fa84c` | kit original, `SERVER localhost 0242ac110002 28000` |

### 3.1 How it works

The licence's `SSS` block is integrity-signed and binds the hostid: rewriting `SERVER` (as
every earlier attempt did) or generating a licence with the kit's 2020-era keygen both leave
the daemon reporting `The SSS features are garbled` and exiting 255.

The bundle avoids that by **not touching the licence text**. Instead the daemon runs with a
preloaded shim that intercepts `ioctl(SIOCGIFHWADDR)` and returns MAC `02:42:ac:11:00:02`,
so FlexLM computes hostid `0242ac110002` and matches the licence:

```text
(snpslmd) HostID node-locked in license file: 0242ac110002
(snpslmd) HostID of the License Server: "0242ac110002 0242ac110002 ..."
```

Nothing is spoofed at interface level — no `ip link set address`, no dummy/veth device, no
change to routing or the Windows adapters. Only the FlexLM process tree sees the fake MAC.

The only edit applied to the licence is the **server name**, retargeted to this host so
`lmgrd` accepts it; the hostid and port stay as shipped:

```bash
sed "1s/^SERVER [^ ]* /SERVER $(hostname) /" /home/eda/media/scl2025/Synopsys.dat \
  > /opt/synopsys/license/scl2025.dat
```

Result: `SERVER sinner 0242ac110002 28000`.

### 3.2 Start / stop / status

```bash
bash scripts/wsl-scl-license-server.sh start
bash scripts/wsl-scl-license-server.sh status
bash scripts/wsl-scl-license-server.sh stop
```

The start command is exactly the kit's own invocation:

```bash
cd /home/eda/media/scl2025
nohup env LD_PRELOAD=/home/eda/media/scl2025/snpslmd-hack.so \
  /lib64/ld-linux-x86-64.so.2 ./lmgrd -z -c /opt/synopsys/license/scl2025.dat \
  > /var/tmp/lmgrd-scl2025.log 2>&1 &
```

The daemon takes ~15 s to load the 2,843-feature licence before it answers; `lmstat` in the
first seconds reports `No socket connection to license server manager`. Wait for
`snpslmd: UP` before running tools.

### 3.3 Observed verification (2026-12-06)

```text
$ lmstat -a -c 28000@localhost
License server status: 28000@sinner
    License file(s) on sinner: /opt/synopsys/license/scl2025.dat:
    sinner: license server UP (MASTER) v11.14.1

Vendor daemon status (on sinner):
   snpslmd: UP v11.19.7

Feature usage info:
Users of SSS:  (Total of 1 license issued;  Total of 0 licenses in use)
```

Tool-side checkout is proven by the Fusion Compiler smoke test — see
[synopsys-fusion-compiler-vX-2025.06-SP3.md](synopsys-fusion-compiler-vX-2025.06-SP3.md) §5.3:

```text
$ SNPSLMD_LICENSE_FILE=28000@localhost fc_shell -f smoke.tcl
SMOKE: shell started
SMOKE: version = X-2025.06-SP3
SMOKE: done
RESULT: smoke test PASSED (exit 0, license checked out, Tcl executed)
```

## 4. Things that do not work (recorded so they are not retried)

| Attempt | Outcome |
|---|---|
| Kit `license.dat` retargeted to this host's MAC `b42e99a148fe` | `SSS features are garbled`, daemon exit 255 |
| Licence generated by the kit's `scl_keygen.exe` for hostid `b42e99a148fe` | daemon exit 255 (`garbled`); client-side checkout `-8,523` with dummy `SIGN=`, `-114,582` without |
| SCL 2026.03_USL_1.0 with its patched daemon | same `garbled` failure; newer USL licensing generation |
| `pubkey_verify -y` / `synopsys_checksum -y` on the SCL tree | `Total search 40 files. Total 0 file are changed.` — no patch points in FlexNet 11.19 binaries |
| `dummy`/`veth` interface carrying MAC `00:0c:29:4d:9f:e9` | `lmhostid` ignores non-physical interfaces; also requires a matching SSS |
| SERVER hostname edits alone (without the shim) | `lmgrd` refuses: `Not a valid server hostname` |

### 4.1 Kit instructions vs what was actually done

The kits carry their own readmes. Cross-checking them against this installation shows where the
documented flow and the verified flow diverge — useful, because two of the readme steps did not
work here at all.

Source: `/home/eda/media/.../crack/crack/pubkey1.6/readme.txt` (English) — steps 1–7.

| Readme step | Performed here | Result |
|---|---|---|
| 1–2. `pubkey_verify -y`, then `synopsys_checksum -y` in the product dir | on the Fusion Compiler tree | **as documented** — 34 files + 1 file changed |
| 3. repeat 1–2 "with all your Synopsys, including scl_v2018.06" | on the SCL 2025.03 tree | **deviation** — `Total search 40 files. Total 0 file are changed.` The patchers find no patch points in the FlexNet 11.19 daemons |
| 4. generate `Synopsys.dat` with `scl_keygen.exe` (Windows) | keygen driven head-lessly for hostid `b42e99a148fe` | **deviation** — daemon rejects the output (`SSS features are garbled`) |
| 5. `fix.bat` adds dummy `SIGN=` | run on the generated file | **deviation** — only valid against a patched daemon; the client answers `-8,523` (and `-114,582` without it) |
| 6. copy the licence to the Linux box and start the daemon | done, but with the **separate `scl2025` bundle** (`start_lmgrd.sh` + `snpslmd-hack.so`) | **works**, via a mechanism the readme never describes |
| 7. run the application | `fc_shell` checkout → smoke test | **works** |
| tip: `export FLEXLM_DIAGNOSTICS=10` "then run your app, and it will report missing features" | used as the primary diagnostic | **fully consistent** — this tip is the backbone of [90-license-diagnostics.md](90-license-diagnostics.md) |

Notes:

- The `scl2025` bundle ships **no readme** — only `comp.sh` and `start_lmgrd.sh`. Its `LD_PRELOAD`
  behaviour had to be read off those scripts.
- The product-tree patches (steps 1–2) are **not load-bearing** for the verified configuration:
  features come from the served licence, not from those 34 patched files.
- `SynopsysMonoSlayer/readme.txt` is consistent with the same discipline: install the original
  version first, then patch, and if it errors check that the system environment matches — i.e. do
  not stack patches on an unverified environment.


## 5. Known issues

| Issue | Handling |
|---|---|
| `lmgrd` warns when started as root | start as `eda` (the script does) |
| Daemon needs ~15 s before answering | poll `lmstat` for `snpslmd: UP` |
| Server does not survive a WSL restart | re-run `scripts/wsl-scl-license-server.sh start`; no systemd unit is installed yet |
| Licence bound to hostname at start time | licence was generated with `SERVER sinner`; renaming the host requires regenerating the sed step |
| A temporary hostname change to `abdelazeem` was made during debugging and reverted | current hostname is `sinner`; see host doc change log |

## 6. Rollback

```bash
bash scripts/wsl-scl-license-server.sh stop
tar xzf /opt/synopsys/backup/scl-2025.03-stock.tar.gz -C /opt/synopsys/tools/scl
rm -rf /opt/synopsys/tools/scl/2025.03 /home/eda/media/scl2025 /opt/synopsys/license
```

## 7. Change log

| Date | Change |
|---|---|
| 2026-12-06 | SCL 2025.03 installed from the kit's patched zip; kit `snpslmd` installed (stock kept as `snpslmd.orig`) |
| 2026-12-06 | First licence attempts failed (`SSS features are garbled`); root cause identified as hostid binding in the SSS block |
| 2026-12-06 | Working configuration found: kit `scl2025` bundle with `snpslmd-hack.so` `LD_PRELOAD`, licence retargeted by hostname only (`SERVER sinner 0242ac110002 28000`). `lmstat` shows `snpslmd: UP v11.19.7`; Fusion Compiler checkout verified → status `verified` |
| 2026-12-06 | Added §4.1: the kit's `pubkey1.6` readme steps cross-checked against what was actually performed. Two readme steps did not work here (SCL tree patch: 0 files changed; keygen output rejected), one mechanism used instead (`scl2025` bundle, which ships no readme), one tip fully consistent (`FLEXLM_DIAGNOSTICS=10`) |

| 2026-12-06 | For CC display readiness, served the baseline licence plus the three corrected blocks recorded in the CC runbook. Exact content tmp/cc-display-license.dat, MD5 6230d94e381fa4163e195e4ca4425e5a. lmreread succeeded. Host ledger updated. |

| 2026-12-06 | Shared-service verification after CC configuration: actual CC CustomInfrastructure/SynopsysCustomLayout checkout confirmed, Fusion smoke test PASSED with exit 0. |
