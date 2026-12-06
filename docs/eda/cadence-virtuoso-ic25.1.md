---
doc: tool
vendor: Cadence
tool: Virtuoso Studio
version: IC25.1 (25.10.060)
platform: RHEL 8.10 (WSL2)
status: prepared
last-verified: 2026-12-05
---

# Cadence Virtuoso Studio IC25.1 (v25.10.060) — Setup

Host-wide facts (RAM, hostid, limits, GUI) live in
[00-host-wsl-rhel8.md](00-host-wsl-rhel8.md). This document covers only Virtuoso.

---

## 1. Platform support

| Requirement | Source | Host |
|---|---|---|
| RHEL 8 **or** RHEL 9 for IC25.1 | Cadence forum (Cadence staff), IC25.1 release notes in media `README.txt` | RHEL 8.10 ✅ |
| 64-bit only | release notes | ✅ |
| Motif + X11 | product requirements | installed ✅ |
| `ksh` (IScape) and `csh` (e.g. `cds_plat`) | installer behaviour | `ksh` ✅, `/bin/csh → tcsh` ✅ |
| `libnsl.so.1` | common RHEL 8 failure | installed ✅ |
| 80 GB+ free for tool + PDKs | Cadence guidance | 944 GB ✅ |
| Non-root install | InstallScape | `eda` owns `/opt` targets ✅ |

> The authoritative list is `checkSysConf` inside the installed tree, plus the media
> `README.txt`. Anything below not backed by those two is marked `inferred`.

---

## 2. Gaps

### 2.1 Already satisfied (shared baseline)

`motif` · `libXp` (required by Cadence) · `libXmu libXt libXpm libXtst libXi libXrender
libXext libXft libXcomposite libXdamage libXcursor libXrandr libSM libICE` · `mesa-libGL
mesa-libGLU` · `libnsl libnsl2` · `ksh` + `tcsh` · `ncurses-compat-libs` · `glibc-devel`
with `/usr/lib64/libdl.so → libdl.so.2` · `redhat-lsb-core` · X11 + DejaVu fonts ·
`hostname -f` → `sinner.localdomain` over IPv4 · `nofile` 65536 · 24 GB / 16 vCPU ·
ext4 · mirrored networking, hostid `B4-2E-99-A1-48-FE`.

### 2.2 Applied — packages

```bash
sudo dnf install -y libXScrnSaver libusb apr-util libpng12 xorg-x11-server-Xvfb
```

Installed 2026-12-05:

| Package | Installed version | Why (`inferred` unless noted) |
|---|---|---|
| `libXScrnSaver` | 1.2.3-1.el8 | provides `libXss.so.1` |
| `libusb` | 0.1.5-12.el8 | `libusb-0.1.so.4` |
| `apr-util` | 1.6.1-9.el8_10.1 | installer/adjacent dependencies |
| `libpng12` | 1.2.57-7.el8_10 | legacy PNG path |
| `xorg-x11-server-Xvfb` | 1.20.11-28.el8_10.8 | headless `virtuoso -nograph`, batch SKILL |

### 2.3 Applied — kernel and limits

| Setting | Before | Now (verified 2026-12-05) | Why |
|---|---|---|---|
| `vm.max_map_count` | 65530 | **262144** | Virtuoso/Assura are mmap-heavy; failures on large layouts |
| stack soft limit | 8192 KB | **unlimited** | deep SKILL recursion / netlisting |
| `fs.inotify.max_user_watches` | 524288 | unchanged | already sufficient |
| `kernel.shmmax` / `shmall` | ~2^64 | unchanged | already sufficient |
| `nofile` soft | 10240 → 65536 | **65536** | host baseline |

```bash
# kernel
echo 'vm.max_map_count = 262144' | sudo tee /etc/sysctl.d/99-eda.conf
sudo sysctl --system

# stack, for PAM sessions (login shell, sudo, su)
printf '*    soft  stack  unlimited\n*    hard  stack  unlimited\n' \
  | sudo tee -a /etc/security/limits.d/99-eda.conf

# stack, for WSL shells that start without PAM
echo 'ulimit -Ss unlimited 2>/dev/null || true' | sudo tee -a /etc/profile.d/99-eda-ulimit.sh
```

Observed 2026-12-05: `sysctl -n vm.max_map_count` → `262144`.

| Context | `nofile` soft | `stack` soft |
|---|---|---|
| `bash -lc` | 65536 | unlimited |
| `sudo -u eda bash -c` | 65536 | unlimited |
| `su - eda -c` | 65536 | unlimited |
| `wsl -d RHEL8 -- bash -c` (no login) | 65536 | 8192 |

Launch Virtuoso from a login shell, `sudo`, or `su`; a bare non-login `bash -c` keeps the
default 8 MB stack.

### 2.4 Deliberately not installed

| Item | Why not |
|---|---|
| `compat-db47`, `compat-openssl10` | IC6.1.8 / IC617-era workarounds; not in RHEL 8 repos |
| i386 / `:i686` libraries | IC25.1 is 64-bit only |
| Replacing the tool's bundled `libstdc++.so.6` | common forum hack; breaks sibling tools |
| `libdl.so` symlink | already present via `glibc-devel` |

---

## 3. Install flow

```bash
# 1. stage media on ext4 (never /mnt/d — 9p is slow and breaks locking)
mkdir -p /home/eda/media
# <media path not yet known — no IC25.1 media is present on this host>
cp -r /mnt/d/Downloads/<IC25.1-media-dir> /home/eda/media/IC25.1

# 2. InstallScape (root, one-time)
cd /home/eda/media/IC25.1*/CDROM1
sudo ./SETUP.SH                      # accept default target /opt/cadence/iscape

# 3. the tool itself (as eda, non-root)
/opt/cadence/iscape/bin/iscape.sh    # Local directory/Media install
                                     # source: /home/eda/media/IC25.1*/CDROM1
                                     # target: /opt/cadence/IC25.1

# 4. vendor validator — the authoritative gap list
/opt/cadence/IC25.1/tools/bin/checkSysConf IC25.1
```

Run `checkSysConf` **before** chasing anything else; it names the exact packages this
release expects. Record its output in §5.

If Virtuoso prints
`WARNING: HOST DOES NOT APPEAR TO BE A CADENCE SUPPORTED LINUX CONFIGURATION`,
set the documented bypass (§4) — the WSL2 kernel (6.18) is far newer than Cadence's
whitelist.

---

## 4. Environment

```csh
# ~/.cshrc
setenv CDS_INST_DIR /opt/cadence/IC25.1
setenv PATH ${CDS_INST_DIR}/tools/bin:${CDS_INST_DIR}/bin:${PATH}
setenv CDS_LIC_FILE 5280@<licserver>          # or LM_LICENSE_FILE
setenv W3264_NO_HOST_CHECK 1                  # only if the OS check warns
# WSLg workarounds — add only if needed:
# setenv XLIB_SKIP_ARGB_VISUALS 1             # blank window / BadMatch
# setenv LIBGL_ALWAYS_SOFTWARE 1              # GL crash in layout
```

Bash equivalent: `export VAR=value`.

**Licensing**

| Model | Setup |
|---|---|
| Served | `CDS_LIC_FILE=5280@licserver`; WSL NAT client works outbound |
| Node-locked | hostid = `B4-2E-99-A1-48-FE` (physical Ethernet, via mirrored networking — host doc §4) |
| Local `lmgrd` + `cdslmd` | needs port 5280 + vendor port open through Windows firewall |

---

## 5. Verification

```bash
checkSysConf IC25.1                      # expect: no missing packages
virtuoso &                               # GUI under DISPLAY=:0
virtuoso -nograph < test.il              # batch, needs Xvfb or -nograph support
lmstat -a -c 5280@<licserver>            # license checkout
```

| Check | Expected | Observed |
|---|---|---|
| `checkSysConf IC25.1` | no gaps | _pending install_ |
| GUI launch | window renders, menus usable | _pending_ |
| Library Manager | opens, creates library | _pending_ |
| Batch SKILL | runs headless | _pending_ |
| License | checkout OK | _pending_ |
| Host prerequisites (pre-install) | all present | ✅ 5/5 packages, `vm.max_map_count=262144`, stack `unlimited`, `Xvfb` at `/usr/bin/Xvfb` |

---

## 6. Known issues

| Issue | Cause | Handling |
|---|---|---|
| OS-check warning at launch | kernel 6.18 vs Cadence whitelist | `W3264_NO_HOST_CHECK=1` |
| Blank/black windows | WSLg compositing + Motif | `XLIB_SKIP_ARGB_VISUALS=1` |
| GL crash in layout | WSLg GL path | `LIBGL_ALWAYS_SOFTWARE=1` |
| Tiny fonts on HiDPI | Motif ignores scaling | `Xft.dpi: 120` in `~/.Xresources` |
| WSL2 unsupported | vendor policy | no support tickets; keep VM/bare-metal fallback |

---

## 7. Change log

| Date | Change |
|---|---|
| 2026-12-05 | Requirements audited against Cadence platform statements; gap list written; status `planned` (nothing applied yet) |
| 2026-12-05 | Gap set applied: `libXScrnSaver libusb apr-util libpng12 xorg-x11-server-Xvfb`; `vm.max_map_count=262144`; stack `unlimited`; hostid switched to `B4-2E-99-A1-48-FE` (mirrored networking). Status → `prepared` |
| 2026-12-05 | Stack limit also added to `limits.d` so `sudo`/`su` sessions get it; verified login, `sudo`, `su`, and the non-login caveat |
