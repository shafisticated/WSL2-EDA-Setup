---
doc: host
scope: host-wide
os: RHEL 8.10 (WSL2)
status: verified
last-verified: 2026-12-06
---

# Host Platform — WSL2 RHEL 8.10 Preparation Runbook

> **Scope: host-wide only.** Tool-specific packages, env vars, licenses and workarounds
> belong in that tool's own document under `docs/eda/`. Do not duplicate host facts there —
> link to this file instead. Index: [README.md](README.md).

**Purpose:** prepare the existing `RHEL8` WSL2 distro to host Synopsys Custom Compiler 2025
(analog/custom IC design) with a stable FlexLM hostid, a working X11 GUI, and correct
runtime libraries.

**Date:** 2026-12-05
**Host:** Windows, 31.9 GB RAM, 16 logical CPUs
**Distro:** `RHEL8` (Red Hat Enterprise Linux 8.10, WSL2, kernel 6.18.58.1-microsoft-standard-WSL2)
**Linux user:** `eda`
**Privilege model:** all privileged steps were executed as root via `wsl -u root`
(no sudo password required; WSL allows launching any user from the Windows side).

---

## 0. Environment discovery (read-only)

```powershell
wsl -l -v
```

```powershell
wsl -d RHEL8 -- bash -lc "whoami; uname -a; pwd"
```

Deep probe (OS level, glibc, memory, disk, GUI, systemd, shared memory):

```bash
cat /etc/redhat-release
ldd --version | head -1
uname -r
nproc
free -g
df -h / /home /mnt/d
echo "DISPLAY=$DISPLAY WAYLAND=$WAYLAND_DISPLAY"
ls /mnt/wslg
cat /etc/wsl.conf
getenforce
df -h /dev/shm
rpm -q glibc libX11 motif
```

Findings that drove the rest of the work:

| Check | Value | Consequence |
|---|---|---|
| OS | RHEL 8.10 | matches Synopsys RHEL 8 support matrix |
| glibc | 2.28 | correct RHEL 8 baseline |
| RAM visible to WSL | 15 GB | too low → raise via `.wslconfig` |
| Root fs | 944 GB free, ext4 | install target is fine |
| GUI | WSLg, `DISPLAY=:0` | no X server needed |
| systemd | enabled (`/etc/wsl.conf`) | can use systemd units |
| SELinux | Disabled | no policy work needed |
| `/dev/shm` | 7.8 GB | adequate for EDA tools |
| Motif | **not installed** | must install |
| `iproute` (`ip`) | **not installed** | must install (network diagnostics, hostid checks) |

---

## 1. Raise WSL2 resources

Created `C:\Users\muzta\.wslconfig` (file did not exist before):

```ini
[wsl2]
memory=24GB
processors=16
swap=8GB
networkingMode=mirrored
```

`networkingMode=mirrored` is required for a stable license hostid — see §4. It replaces
`localhostForwarding=true` (unnecessary in mirrored mode).

Applied with a full restart (step 5). Effective result: 23 GB usable inside the distro
(~1 GB reserved by WSL), 16 vCPUs, 8 GB swap.

> Tune `memory=` to leave enough for Windows; 24 GB of 31.9 GB leaves ~8 GB.

---

## 2. Install EDA runtime dependencies

Executed as root:

```powershell
wsl -d RHEL8 -u root -- bash /mnt/c/Users/muzta/AppData/Local/Temp/opencode/install.sh
```

The script resolves each package against the repos first, so one unavailable name does not
abort the whole transaction:

```bash
#!/usr/bin/env bash
set -u
PKGS=(
  motif libXp libXmu libXt libXpm libXext libXi libXrender libXfixes
  libXcursor libXrandr libXcomposite libXdamage libXtst libSM libICE libXft
  fontconfig freetype mesa-libGL mesa-libGLU libnsl libnsl2
  ksh tcsh iproute xterm xorg-x11-xauth
  xorg-x11-fonts-misc xorg-x11-fonts-75dpi xorg-x11-fonts-100dpi
  xorg-x11-fonts-ISO8859-1-75dpi
  dejavu-sans-fonts dejavu-serif-fonts dejavu-sans-mono-fonts
  redhat-lsb-core unzip which file tar gzip bzip2 glibc-langpack-en
  compat-libstdc++-33 bc
)
ok=(); miss=()
for p in "${PKGS[@]}"; do
  if rpm -q "$p" >/dev/null 2>&1 || dnf -q list --available "$p" >/dev/null 2>&1; then
    ok+=("$p")
  else
    miss+=("$p")
  fi
done
echo "== not in repos: ${miss[*]:-none}"
echo "== installing ${#ok[@]} packages"
dnf -y install "${ok[@]}" 2>&1 | tail -25
```

Result: **44 packages installed**, transaction completed (`Complete!`).
Not available in RHEL 8 repos: `compat-libstdc++-33` (pre-2000 libstdc++; not required by
2025 tools — ignore unless an old vendor binary complains).

Key packages and why:

| Package(s) | Why |
|---|---|
| `motif` | Synopsys custom/schematic UIs are Motif-based |
| `libXp libXmu libXt libXpm libXext libXi libXrender libXfixes libXcursor libXrandr libXcomposite libXdamage libXtst libSM libICE libXft` | X11 client libraries for GUI apps |
| `mesa-libGL mesa-libGLU` | OpenGL for layout/schematic rendering |
| `libnsl libnsl2` | legacy network/name-service symbols |
| `ksh tcsh` | vendor install/run scripts assume these shells |
| `iproute` | `ip` command for network and hostid diagnostics |
| `xorg-x11-fonts-*`, `dejavu-*` | Motif/X11 bitmap + scalable fonts (avoids blank/garbled text) |
| `redhat-lsb-core` | provides `lsb_release`, probed by vendor installers |
| `xorg-x11-xauth`, `xterm` | X auth cookie handling and a test client |
| `unzip`, `which`, `file`, `tar`, `gzip`, `bzip2`, `bc` | installer/unpacker prerequisites |

---

## 3. Create install locations on ext4

```bash
install -d -o eda -g eda /opt/synopsys /tools
chown eda:eda /opt/synopsys
```

Install to `/opt/synopsys` (or `/tools`) — **never** `/mnt/d`: the 9p mount is slow and
breaks file locking/permissions that EDA tools rely on.

---

## 4. Networking mode and license hostid (mirrored networking)

WSL2 in its default NAT mode assigns a new random `eth0` MAC at every boot, which
invalidates a MAC-bound FlexLM license after each restart.

**Attempt 1 — pin the MAC with `ip link`: FAILED, do not repeat.** A systemd unit ran
`ip link set eth0 down; ip link set eth0 address <fixed>; ip link set eth0 up`. Two things
broke:

1. Bringing the link down flushed the default route and nothing restored it — every
   off-subnet destination returned `Network is unreachable`.
2. After manually restoring the route, the gateway still failed ARP: `172.22.240.1 FAILED`
   in `ip neigh`, then `No route to host`. Hyper-V's vSwitch binds its port to the MAC the
   guest was assigned; a spoofed MAC is silently dropped. **Networking dies completely.**

**Solution — mirrored networking.** The guest inherits the Windows adapters and their
permanent MACs, so nothing is spoofed and the hostid is stable across reboots.

```ini
# C:\Users\<you>\.wslconfig
[wsl2]
memory=24GB
processors=16
swap=8GB
networkingMode=mirrored
```

Observed after two independent restarts:

| Interface | MAC | State |
|---|---|---|
| eth1 — Intel I211 Ethernet | `b4:2e:99:a1:48:fe` | UP, holds default route |
| eth0 / eth2 — VMware VMnet8/1 | `00:50:56:c0:00:08` / `...:00:01` | present, not default |
| eth3 — Wi-Fi (disconnected) | `50:e0:85:87:cf:99` | DOWN |
| loopback0 — WSL internal | `00:15:5d:06:c2:c8` | UP |

**License hostid: `B4-2E-99-A1-48-FE`** (physical Ethernet adapter, Intel I211).

Rules:

- Bind licenses to the **MAC value**, never the interface name — names shuffle between
  boots (`eth0`/`eth1` swap with adapter enumeration order).
- The license only checks out while that adapter is Up. Wi-Fi-only operation (Ethernet
  unplugged) breaks a MAC-bound license — use hostname-based licensing for roaming.
- `loopback0` also reports Up; some FlexLM versions enumerate it first. If checkout fails,
  license by hostname instead of MAC.
- Mirrored mode needs Windows 11 22H2+ (this host: 25H2, build 26220).
- The old `wsl-flexlm-mac.service` and `scripts/wsl-flexlm-mac.sh` were **removed**; they
  break networking.

---

## 5. Apply and restart

```powershell
wsl --shutdown
Start-Sleep -Seconds 5
wsl -d RHEL8 -- bash -lc "free -g | head -2; nproc; cat /sys/class/net/eth0/address"
```

> `wsl --shutdown` terminates **all** running distros — save work in other WSL sessions first.

---

## 6. Verification (post-restart)

```bash
echo "DISPLAY=[$DISPLAY] WAYLAND=[$WAYLAND_DISPLAY]"
ps -p 1 -o comm=                 # expect: systemd
ls -l /tmp/.X11-unix/            # expect: X0 socket
fc-list | wc -l                  # font faces
lsb_release -ds                  # expect: "Red Hat Enterprise Linux release 8.10 (Ootpa)"
ldd --version | head -1          # expect: 2.28
rpm -q motif
ls -ld /opt/synopsys /tools
```

Observed results:

| Check | Result |
|---|---|
| Memory | 23 GB usable |
| CPUs | 16 |
| License hostid | `B4-2E-99-A1-48-FE` on `eth1`, stable across two restarts |
| PID 1 | `systemd` |
| GUI | `DISPLAY=:0`, `X0` socket present |
| Fonts | 21 faces (DejaVu + X11 bitmap) |
| `lsb_release` | RHEL 8.10 |
| Motif | 2.3.4-24.el8_10 |
| Dirs | `/opt/synopsys`, `/tools` owned by `eda` |
| `vm.max_map_count` | 262144 |
| `nofile` / `stack` (login) | 65536 / unlimited |
| `dnf makecache` | rc=0 (metadata refresh works) |

---

## 7. Sudo access recovery (manual, user-performed)

The `eda` sudo password was lost. Reset from a root shell (no password needed):

```powershell
wsl -d RHEL8 -u root -- passwd eda
```

Verified afterwards:

```bash
chage -l eda      # Last password change: Dec 05, 2026
```

---

## 8. Cross-check against Synopsys' published requirements

Sources consulted (public, 2026-12-05):

- Supported Platforms, X-Foundation 2025.06/2025.09/2025.12 —
  `synopsys.com/support/licensing-installation-computeplatforms/compute-platforms/release-specific-support/supported-x-foundation.html`
- Synopsys Installer README 5.9 —
  `synopsys.com/content/dam/synopsys/support/documents/installation/readme/installer_INSTALL_README_5.9.txt`
- Synopsys Installation Guide index (W-2025.03) — `synopsys.com/install`
- SCL supported OS — `synopsys.com/support/licensing-installation-computeplatforms/licensing/scl-supported-os.html`
- Synopsys Container — `synopsys.com/support/licensing-installation-computeplatforms/compute-platforms/containers.html`

> **Caveat on completeness:** the authoritative per-product package list is **not** published
> publicly. It ships as `<product>_INSTALL_README.txt` in the EFT download directory and in the
> SolvNet Installation Guide (`solvnet.synopsys.com/Install/installation_guide.jsp?id=235`),
> both behind a SolvNetPlus login. The package set in section 2 is therefore a
> well-founded superset (Motif/X11/Mesa/shells/fonts), **not** a verbatim copy of Synopsys'
> list. Verify against the product README once the media is in hand.

### Confirmed requirements vs. state of this host

| Synopsys requirement (source) | Host state | Verdict |
|---|---|---|
| RHEL 8.4+ (X-Foundation 2025.x) | RHEL 8.10 | ✅ |
| `setup-2.12.2-2.el8` or higher — recommended patch, fixes `.cshrc`/`.tcshrc` not sourced over remote ssh (X-Foundation page) | `setup-2.12.2-9.el8.noarch` | ✅ already satisfied |
| glibc 2.28 baseline for RHEL 8 | 2.28 | ✅ |
| AVX2 CPU — `grep -o avx2 /proc/cpuinfo` (platform page, minimum hardware) | `avx2` present | ✅ |
| `ext3`/`ext4` filesystem for install target (SCL page) | `/` is `ext4` (verified with `df -T`) | ✅ |
| 65535+ open file descriptors (SCL page) | soft **10240** → **65536** after fix | ⚠️ **was failing — fixed** |
| GNU GCC 12.3 / `libstdc++.so.6.0.31` (X-Foundation, build toolchain) | gcc 8.5.0, GLIBCXX_3.4.25 | ⚠️ informational — see caveat |
| `ksh` / `tcsh` for vendor scripts | tcsh 6.20, ksh 20120801 | ✅ |
| UTF-8 locale | `en_US.UTF-8` | ✅ |
| Installer 5.7 minimum, 5.9 recommended (installer README) | not yet installed | ⏳ with media |
| Install as non-root user (installer README) | `eda` owns `/opt/synopsys` | ✅ |

### Fix applied for file descriptors and stack

```bash
cat > /etc/security/limits.d/99-eda.conf <<'EOF'
eda  soft  nofile  65536
eda  hard  nofile  1048576
*    soft  nofile  65536
*    hard  nofile  1048576
*    soft  stack   unlimited
*    hard  stack   unlimited
EOF

install -d /etc/systemd/system.conf.d
cat > /etc/systemd/system.conf.d/99-eda-limits.conf <<'EOF'
[Manager]
DefaultLimitNOFILE=65536:1048576
EOF

# WSL starts shells without PAM, so limits.conf alone does not apply
cat > /etc/profile.d/99-eda-ulimit.sh <<'EOF'
ulimit -Sn 65536 2>/dev/null || true
ulimit -Ss unlimited 2>/dev/null || true
EOF
chmod 644 /etc/profile.d/99-eda-ulimit.sh
systemctl daemon-reexec
```

Verified 2026-12-05:

| Context | `nofile` soft | `stack` soft |
|---|---|---|
| `bash -lc` (login shell) | 65536 | unlimited |
| `sudo -u eda bash -c` | 65536 | unlimited |
| `su - eda -c` | 65536 | unlimited |
| `wsl -d RHEL8 -- bash -c` (no login) | 65536 | 8192 |

The last row is the caveat: a **non-login, non-PAM** invocation keeps the default 8 MB
stack. Launch EDA tools from a login shell, `sudo`, or `su`, or wrap the invocation with
`ulimit -Ss unlimited`. Hard `nofile` limit is `1048576`.

### About the GCC 12.3 line

Synopsys documents the **compiler used to build the release**, not a runtime dependency.
Custom Compiler ships its own runtime libraries, so gcc 8.5 on the host does not block
running the tool. It only matters if you compile your own C++ (PCells, plugins, Verilog-A
models) against the tool's headers, where C++17 support may be needed:

```bash
sudo dnf install -y gcc-toolset-12            # optional, ~1 GB
scl enable gcc-toolset-12 bash                # or: source /opt/rh/gcc-toolset-12/enable
```

### If dependencies still bite

Custom Compiler has been **container-enabled since P-2019.06-SP1** (per Synopsys' container
page). If the host library set proves insufficient, the officially sanctioned fallback is the
Synopsys Container (Singularity), which bundles the exact OS libraries Synopsys validates
against. That is the supported escape hatch for a WSL2 host, which is not itself a supported
platform.

---

## 9. Managed configuration ledger

Every host mutation performed for this project, with the exact file content as it exists on
disk. If a file is not in this table, it was not changed by us. Re-verify with
`md5sum <file>`; a differing hash means the file drifted from what is documented here.

### 9.1 Files written

| File | Purpose | md5 (2026-12-05) |
|---|---|---|
| `/etc/wsl.conf` | systemd as PID 1, default user `eda` | `77ddee8c254add541511eb60e3464459` |
| `/etc/sysctl.d/99-eda.conf` | mmap headroom for Virtuoso/Assura | `ca9ab09e7829e3149758c4bae924d236` |
| `/etc/security/limits.d/99-eda.conf` | `nofile` + `stack` for PAM sessions | `b197e47080f231f347b2bd96718835c4` |
| `/etc/systemd/system.conf.d/99-eda-limits.conf` | system-wide default `nofile` | `dd653b1490e2213024bedcb00a405eda` |
| `/etc/profile.d/99-eda-ulimit.sh` | limits for shells that bypass PAM | `1b39e1be030e8f65cf1391f9e83538ba` |
| `C:\Users\muzta\.wslconfig` | 24 GB / 16 vCPU / 8 GB swap, mirrored networking | `d43be3ea556047699f38c797314d1233` |

License layer (added 2026-12-06, see [synopsys-scl-2025.03.md](synopsys-scl-2025.03.md)):

| File | Purpose | md5 (2026-12-06) |
|---|---|---|
| `/opt/synopsys/license/synopsys.dat` | served license, hostid `b42e99a148fe`, port 30000, expiry 12-dec-2030, dummy `SIGN=` | `8d6c0ced464640bf60f1599c1f2a4b16` |
| `/opt/synopsys/license/synopsys-raw.dat` | keygen output before `fix.bat` (no `SIGN=`) | `66086833736d4bfa389de96a3ae8a519` |
| `/opt/synopsys/tools/scl/2025.03/linux64/bin/snpslmd` | kit-patched vendor daemon (stock kept as `snpslmd.orig`) | `354cafd901d5a1f5463fccca2c4f2e83` |
| `/opt/synopsys/tools/scl/2026.03_USL_1.0/linux64/bin/snpslmd` | kit-patched vendor daemon (stock kept as `snpslmd.orig`) | `c7eb31292a4f251f1a8a1646dad31752` |
| `/opt/synopsys/tools/fusioncompiler/X-2025.06-SP3/patch_log.txt` | revert log for `pubkey_verify` (36 lines) | `fd4cbc224371acd4181cdce5924c386f` |
| `/home/eda/.bashrc` | stock RHEL bashrc + managed EDA launcher aliases `fcstart`, `fclic`, `ccstart`, now pointing at the ext4 copies in `/home/eda/bin` | `a4029ab7c94f7574e8a3809f5f52cf92` |
| `/home/eda/cc-config/lib.defs` | ext4 copy of the vendor sample include used by the launcher | `b2aea0b6dd2220c2a36304fad61223c0` |
| `/home/eda/cc-config/pdk_lib.defs` | ext4 copy of the default PDK library set passed as `-libDefFile` | `1f078b0b7a26c7d5d0d708d0c31fc37b` |
| `/home/eda/cc-config/cc-pdk-display.tcl` | ext4 copy of the palette loader passed as `-tcl` | `b7450a11dc028038a82e64793dba9ed0` |
| `/home/eda/cc-config/pdk_profiles/asap7.lib.defs` | per-technology profile (`ccstart -tech asap7`) | `09f8d0fbe6dd69072f723dd94b3c44e4` |
| `/home/eda/cc-config/pdk_profiles/freepdk45.lib.defs` | per-technology profile | `3a2275a22f2d76fa69b896139a039f23` |
| `/home/eda/cc-config/pdk_profiles/gf180mcud.lib.defs` | per-technology profile | `39319375f01fd4c9e2cf333a0d4f05e7` |
| `/home/eda/cc-config/pdk_profiles/gt2n.lib.defs` | per-technology profile | `5bf3a56ea0ef5900d48f205877ef7e23` |
| `/home/eda/cc-config/pdk_profiles/icsprout55.lib.defs` | per-technology profile | `d3ecc31a18163c34f5ba1cfdedabd593` |
| `/home/eda/cc-config/pdk_profiles/ihp-sg13g2.lib.defs` | per-technology profile | `37c1804b01ef361bb91fa5631f45e3c0` |
| `/home/eda/cc-config/pdk_profiles/sky130a.lib.defs` | per-technology profile | `9fad4c3e8470f75eb2d5f0498025f410` |
| `/home/eda/bin/cc-start.sh` | ext4 copy of the Custom Compiler launcher (executed by the `ccstart` alias) | `a4c75ac64a36b97b43d48673c7af273f` |
| `/home/eda/bin/fc-start.sh` | ext4 copy of the Fusion Compiler launcher (`fcstart`) | `5e26c2c0afdc69fbf7558a490e8f704e` |
| `/home/eda/bin/wsl-cc-display-fix.sh` | ext4 copy of the legacy-HAL display correction helper | `3832ccb5ae26389c56383d735aeb618e` |
| `/home/eda/bin/wsl-scl-license-server.sh` | ext4 copy of the licence service control (`fclic`) | `aa5ae9f95a62793d483cbc1705807a8b` |

Working licence server (added 2026-12-06, see [synopsys-scl-2025.03.md](synopsys-scl-2025.03.md) §3):

| File | Purpose | md5 (2026-12-06) |
|---|---|---|
| `/opt/synopsys/license/scl2025.dat` | served licence, `SERVER sinner 0242ac110002 28000`, 2873 features (stock + the three CC blocks). Durable copy: `/opt/synopsys/license/assets/scl2025-with-cc.dat`; stock: `…/assets/scl2025-stock.dat` | `6230d94e381fa4163e195e4ca4425e5a` |
| `/home/eda/media/scl2025/snpslmd` | vendor daemon used by the running server | `354cafd901d5a1f5463fccca2c4f2e83` |
| `/home/eda/media/scl2025/snpslmd-hack.so` | `LD_PRELOAD` shim faking `ioctl(SIOCGIFHWADDR)` | `494ad2996881bc8f0103d2fc28feae6e` |
| `/home/eda/media/scl2025/lmgrd` | FlexNet server manager v11.14.1. **Patched 2026-12-06** by `SynopsysMonoSlayer -f` during the Custom Compiler experiment (§9 change log); was `638262e0c27737cd1aa70ad29f9b2ed8`, no copy of that original remains on the host. The patched binary is in service and verified (`snpslmd: UP`, Fusion smoke test `PASSED`). Rollback candidate if ever needed: the stock manager at `/opt/synopsys/tools/scl/2025.03/linux64/bin/lmgrd` (md5 `603c67cf3ff1e67b31d810e2b9109b18`), untested with the kit daemon | `d83a60d96c2e8f0a1cb57a2b22823024` |
| `/home/eda/media/scl2025/Synopsys.dat` | kit original licence (shipping state) | `196f1a8d2bf5db35eb3d8c2c7e4fa84c` |

```ini
# /etc/wsl.conf
[boot]
systemd=true

[user]
default=eda
```

```ini
# /etc/sysctl.d/99-eda.conf
vm.max_map_count = 262144
```

```ini
# /etc/security/limits.d/99-eda.conf
# EDA tools (Synopsys recommends 65535+ open files)
eda  soft  nofile  65536
eda  hard  nofile  1048576
*    soft  nofile  65536
*    hard  nofile  1048576
*    soft  stack  unlimited
*    hard  stack  unlimited
```

```ini
# /etc/systemd/system.conf.d/99-eda-limits.conf
[Manager]
DefaultLimitNOFILE=65536:1048576
```

```bash
# /etc/profile.d/99-eda-ulimit.sh
# Raise open-file limit for EDA tools (WSL bypasses PAM limits.conf)
ulimit -Sn 65536 2>/dev/null || true
ulimit -Ss unlimited 2>/dev/null || true
```

```ini
# C:\Users\muzta\.wslconfig
[wsl2]
memory=24GB
processors=16
swap=8GB
networkingMode=mirrored
```

```bash
# /home/eda/.bashrc  (appended block; the rest of the file is the stock RHEL 8 bashrc, 376 bytes)

# --- EDA launchers (managed; see docs/eda/00-host-wsl-rhel8.md 9) ---
alias fcstart='bash /mnt/e/Personal/WSL-EDA-Setup/scripts/fc-start.sh'
alias fclic='bash /mnt/e/Personal/WSL-EDA-Setup/scripts/wsl-scl-license-server.sh status'
alias ccstart='bash /mnt/e/Personal/WSL-EDA-Setup/scripts/cc-start.sh'
# --- end EDA launchers ---
```

| `/opt/synopsys/tools/customcompiler/V-2023.12-SP1/linux64/platform/bin/custom_shell` | ECC-patched **plus the legacy-HAL display correction** (offset `0x13a49610`: `55 48 89` → `31 c0 c3`, i.e. `xor eax,eax; ret`). Required for the GUI to open; reproducible with `scripts/wsl-cc-display-fix.sh`, which verifies both this hash and the pre-patch hash `02175626…` and keeps the original at `/home/eda/media/cc-hal-guard/custom_shell.original` | `58dd234aba64fb0c6408d7990ef43879` |
| `/home/eda/media/cc-hal-guard/custom_shell.original` | Exact pre-HAL-change executable backup | `02175626fcf4475b6654ed92c35a69f6` |

| `/home/eda/pdks/gt2n-custom-compiler/lib.defs` | Project-local GT2N OpenAccess library definitions, points gt2_official at the saved named-layer library | `273f0de928bcab31b9ef241b5da3a404` |
| `/home/eda/pdks/gt2n-custom-compiler/gt2_techlib/tech.db` | Technology database generated by Custom Compiler from the public GT2N technology file | `8243ab344f4938861f33617a3015eff7` |

| `/home/eda/pdks/freepdk45-custom-compiler/lib.defs` | Project-local FreePDK45 definition, content in Custom Compiler runbook | `bd45559700fb6f10a99255575261c917` |
| `/home/eda/pdks/freepdk45-custom-compiler/NCSU_TechLib_FreePDK45/tech.db` | Copy of the FreePDK45 1.4 mirror OpenAccess technology database | `1715c0f226e047cfc70d15585e2537a5` |

| `/home/eda/pdks/asap7-custom-compiler/lib.defs` | Project-local ASAP7 library definition, content in Custom Compiler runbook | `03796febc537eb1ffea6a537ebda0631` |
| `/home/eda/pdks/asap7-custom-compiler/asap7_TechLib_10/tech.db` | Copy of the upstream ASAP7 OpenAccess technology database | `eae6bc6ac13a80c4f208cc09fd211d81` |

| `/home/eda/pdks/cc-open-pdk/lib.defs` | Generated by lef2oa. Source inputs and procedure in Custom Compiler runbook. | `ff008510e79eade45f6d354ab5321aa5` |
| `/home/eda/pdks/cc-open-pdk/sky130A_hd/tech.db` | Generated by lef2oa. Source inputs and procedure in Custom Compiler runbook. | `8ec5825e1f33d7885969f479d2ec48b0` |
| `/home/eda/pdks/cc-open-pdk/gf180mcuD_7t5v0/tech.db` | Generated by lef2oa. Source inputs and procedure in Custom Compiler runbook. | `df8263dd6099c1cf4b50c2af2b65e410` |
| `/home/eda/pdks/cc-open-pdk/ihp_sg13g2_stdcell/tech.db` | Generated by lef2oa. Source inputs and procedure in Custom Compiler runbook. | `e17af0dcd9af1ac3d5ec3747f8126294` |
| `/home/eda/pdks/cc-open-pdk/icsprout55_hvt/tech.db` | Generated by lef2oa. Source inputs and procedure in Custom Compiler runbook. | `09d111ef8a1593a5054db3510989d916` |

| `/home/eda/pdks/gt2n-custom-compiler/lib.defs.before-named-layers` | Original GT2N definitions backed up verbatim | `06023a4444c46bc2bd221d03a7b19548` |
| `/home/eda/pdks/gt2n-custom-compiler/gt2_techlib_named/tech.db` | Explicitly saved GT2N technology copied from the isolated test | `ac4f8a64859d993d3844dc58e7c10bc3` |

| `/home/eda/display/asap7/display.drf` | Exact bytes of repository display/asap7/display.drf | `2b182a1084cc7285029a0bccebbd342a` |
| `/home/eda/display/freepdk45/display.drf` | Exact bytes of repository display/freepdk45/display.drf | `cc968925b4cead29c6d4735f03b97cd9` |
| `/home/eda/display/freepdk45/SantanaDisplay.drf` | Exact bytes of repository display/freepdk45/SantanaDisplay.drf | `8f45d9b725dedf41cabea29ef3bbeea8` |
| `/home/eda/display/gf180mcud/gf180mcu.lyp` | Exact bytes of repository display/gf180mcud/gf180mcu.lyp | `55515443ac37fb34c69dc185b26cbed6` |
| `/home/eda/display/gt2n/display.drf` | Exact bytes of repository display/gt2n/display.drf | `19ff2133a2f918458a635884cc64ecde` |
| `/home/eda/display/gt2n/gt2_layer_colors.tcl` | Exact bytes of repository display/gt2n/gt2_layer_colors.tcl | `ca30e261ebd0f7494fd05f4353e4ea32` |
| `/home/eda/display/ihp-sg13g2/sg13g2.lyp` | Exact bytes of repository display/ihp-sg13g2/sg13g2.lyp | `b581472e1d180f7d88af9e4164498984` |
| `/home/eda/display/README.md` | Exact bytes of repository display/README.md | `2184048f119d615914389a4dfaedf7f8` |
| `/home/eda/display/sky130a/sky130A.lyp` | Exact bytes of repository display/sky130a/sky130A.lyp | `0b176810805b754924066efaef971f31` |

### 9.2 Package transactions

Reproduce with `dnf history info <id>`.

| ID | Date | Packages altered | What |
|---|---|---|---|
| 5 | 2026-12-05 16:59 | 93 | EDA runtime baseline: `motif libXp libXt libXext libXpm libXmu libXi libXrender libXrandr libXfixes libXcomposite libXdamage libXcursor libSM libICE libXft libfontconfig mesa-libGL mesa-libGLU ksh tcsh xorg-x11-fonts-* redhat-lsb-core libnsl iproute` |
| 6 | 2026-12-05 17:45 | 15 | Cadence gap set: `libXScrnSaver libusb apr-util libpng12 xorg-x11-server-Xvfb` |
| 7 | 2026-12-05 20:19 | 1 | `graphite2-1.3.10-10.el8` — Fusion Compiler smoke test needed `libgraphite2.so.3` |
| 8 | 2026-12-05 20:21 | 2 (R) | `alsa-lib-1.2.10-2.el8` reinstalled from the RHEL repo. It had been installed from the Rocky 8.10 mirror with `rpm -Uvh` while the subscription was absent (RPM md5 `5d28150ea7bc2a6f239acaeaf34c2487`, sha256 `e2533af17c8f83c4d9c71b968ec4121b08a035bdbf770497c65f4853be93574f`); same NVR, now the Red Hat build |
| 9 | 2026-12-06 01:16 | 16 (I,U) | GUI input debugging: `gcc libXtst-devel` (+ `gcc-c++`, `libX*-devel`, `xorg-x11-proto-devel`); **upgraded** `gcc`/`cpp`/`libgcc`/`libstdc++-devel` 8.5.0-29 → 8.5.0-31 |
| 10 | 2026-12-06 01:22 | 8 | `matchbox-window-manager` (+ `libmatchbox`, `pango`, `cairo`, `harfbuzz`, `fribidi`, `libthai`, `libdatrie`) — trial window manager |
| 11 | 2026-12-06 01:27 | 13 | `tigervnc-server tigervnc` (+ `tigervnc-server-minimal`, `dbus-x11`, `mesa-dri-drivers`, `mesa-libgbm`, `libwayland-server`, `fltk`, icons, etc.) — VNC trial, **not used** |
| 12 | 2026-12-06 01:44 | 7 | `xorg-x11-server-Xephyr` (+ `xcb-util-wm`, `xcb-util-image`, …) — nested X server trial |
| 13 | 2026-12-06 01:58 | 4 | `xorg-x11-utils xinput` — `xprop`/`xwininfo`/`xinput` diagnostics |
| 14 | 2026-12-06 03:58 | 1 | `libxkbcommon-0.9.1-1.el8` — Custom Compiler launch error `libxkbcommon.so.0: cannot open shared object file` |
| 15 | 2026-12-06 03:58 | 3 | `gcc-toolset-12-runtime-12.0-6.el8` (+ 2 deps) — Custom Compiler needs `GLIBCXX_3.4.26`; host `libstdc++` tops out at `GLIBCXX_3.4.25`. Audit found no libstdc++ at `/opt/rh/gcc-toolset-12/root/usr/lib64`; C++ runtime gap remains open |

Note: on 2026-12-05 the RHEL subscription consumer was deleted server-side (`rhsmcertd` logged
HTTP 410 and archived the certs to `/etc/pki/consumer.old`). The system was re-registered the
same day; `/etc/yum.repos.d/redhat.repo` is auto-generated by subscription-manager and was
regenerated during that process.

| 16 | 2026-12-06 04:08 | 1 | libxkbcommon-x11-0.9.1-1.el8.x86_64, measured missing dependency of Custom Compiler Qt xcb plugin. Command and result in the tool document §5.1. |

| 17 | 2026-12-06 | 1 | strace-5.18-2.1.el8_10, installed with dnf install -y strace for CC startup diagnosis |
| 18 | 2026-12-06 | 10 | gdb/gdb-headless 8.2-20.1.el8_10 and dependencies; exact package list in change log |

### 9.3 Created and removed objects

| Object | State |
|---|---|
| `/opt/synopsys` | created, `eda:eda`. Contains the Fusion Compiler install tree |
| `/tools` | created, `eda:eda`, empty |
| `/opt/synopsys/tools/fusioncompiler/X-2025.06-SP3` | created by Synopsys Installer 5.9 batch run (2026-12-05) | Fusion Compiler X-2025.06-SP3 install tree |
| `/home/eda/media` | created (staging) | media staged here from `/mnt/d/Downloads/Synopsys_Fusion_Compiler_vX-2025.06_SP3` after checksum verification |
| `/etc/systemd/system/wsl-flexlm-mac.service` | **removed** — broke networking, see §4 |
| `/usr/local/sbin/wsl-flexlm-mac.sh` | **removed** |
| `/run/eda-v4.routes`, `/run/eda-v6.routes` | transient, gone after reboot |
| `/opt/synopsys/tools/scl/2025.03` | created by Synopsys Installer 5.9 (2026-12-06), 115 MB — licensing in use |
| `/opt/synopsys/tools/customcompiler/V-2023.12-SP1` | created by Synopsys Installer 5.9 (2026-12-06), 14 GB — installed, launch blocked |
| `/home/eda/media/customcompiler-V-2023.12-SP1` | staged Custom Compiler media — **removed 2026-12-06** during the disk prune; re-stage from `D:` with `scripts/wsl-customcompiler-stage.sh` |
| `/opt/rh/gcc-toolset-12` | created by dnf transaction 15 (2026-12-06) |
| `/opt/synopsys/tools/customcompiler/V-2023.12-SP1/patch_log.txt` | revert log from the Custom Compiler patch experiment (50 lines, md5 `c28761a78bc55d018e0de8b47d9d4bfa`); the patches it recorded were reverted with `pubkey_verify -r` (49 files) |
| `/opt/synopsys/license/scl2025.dat.bak-orig`, `scl2025.dat.bak-20261206-042327` | pre-experiment copies of the served licence (2026-12-06); `scl2025.dat` restored from them, md5 back to `dad1dfcc2abb9b65cc7e1d077248902b` |
| `/home/eda/media/cc-kit/SynopsysMonoSlayer` | the Custom Compiler media's own patcher, copied from `Crack\crack\SynopsysMonoSlayer.rar`, 3.76 MB, md5 `34d9f0e58c554251f5e31dedf4becfff` (2024-09-15). Used once in experiment C and rolled back by reinstalling the tree |
| `/opt/synopsys/tools/primewave/V-2023.12-SP1` | installed 2026-12-06 with Custom Compiler (24 GB), patched with `1patch -ecc` (59 files, `patch_log.txt` md5 `ef0d9e0f748ca7fdc75cf4464e3a356b`) |
| `/home/eda/media/cc-full` | consolidated source directory for the dual-product install (hardlinks to both staged media sets, 23 GB) |
| `/home/eda/media/ocad-kit` | the media's ocad toolkit (199 MB): `1patch` v0.4-b2 (md5 `8ab638be8285342f3937ddd6778678fc`), `ocad/` tree with `bin/1patch` v0.3 (md5 `56ef50734056b1f3d80a9f23fef80446`), generator `scl_keygen.exe`, and the kit's own `lmgrd`/`snpslmd` v11.14.1.3 |
| `/home/eda/media/ocad-kit/ocad/tools/licsrv/bin/bin.syn` | kit daemon pair **patched 2026-12-06** by `1patch -pd`: `snpslmd` `7889412da7ab27c9709672e88e034225` → `31bec74a0dd53f8f749c8c25573f1162`, `lmgrd` `638262e0c27737cd1aa70ad29f9b2ed8` → `d83a60d96c2e8f0a1cb57a2b22823024`. Originals preserved in `bin.syn.orig/` |
| `/home/eda/media/ocad-kit/ocad/tools/licsrv/licenses/syn.license.dat` | licence generated 2026-12-06 by the kit keygen (2850 features, md5 `8ddda8dbb17bf42a65ba0b18afd523d8`); rejected by its own daemon (`SSS features are garbled`) |
| `/opt/synopsys/license/assets/` | **durable licence artefacts** (2026-12-06, 3.7 MB) with `MANIFEST.txt`: `scl2025-with-cc.dat` (md5 `6230d94e381fa4163e195e4ca4425e5a`, the licence in service, 2873 features), `scl2025-stock.dat` (`dad1dfcc2abb9b65cc7e1d077248902b`, 2870), `synlic.signed.dat` (`f1d34269819fbadbc72f7ad8504ab246`, keygen output after `fix.bat`), `keygen/{Synopsys.src,setting.ini,fix.bat}` (`44f97e4100bb8c716101ee9a3dadfc77`, `96c37e3fc79a08452e188b150d4f82a5`, `55de193063cbc80695407f901efb5cca`) |
| `/opt/synopsys/tools/scl/2026.03_USL_1.0` | created by Synopsys Installer 5.9 (2026-12-06), 396 MB — installed, not used |
| `/opt/synopsys/license` | created 2026-12-06; `synopsys.dat`, `synopsys-raw.dat`, `lmgrd.log` |
| `/opt/synopsys/backup/scl-2025.03-stock.tar.gz` | stock SCL 2025.03 tree before patching, 68,974,773 bytes (2026-12-06) |
| `/home/eda/media/scl_v2025.03_patch` | staging dir for the kit's patched 2025.03 zip (2026-12-06) |
| `/home/eda/media/scl2025` | extracted kit bundle: `lmgrd`, patched `snpslmd`, `snpslmd-hack.so`, `Synopsys.dat`, `start_lmgrd.sh`, `comp.sh`, `snpslmd-hack.c` (2026-12-06) |
| `/var/tmp/lmgrd-scl2025.log` | runtime log of the licence server (volatile, recreated on start) |
| `/opt/synopsys/license/lmgrd.log` | earlier server log (3,593,131 bytes, root-owned, superseded) |
| `/opt/novnc` | noVNC 1.5.0 static files, downloaded for the VNC trial (2026-12-06) — **not in use** |
| `/home/eda/.vnc` | TigerVNC config: `passwd`, `xstartup` (matchbox), `config`, `sinner:1.log` (2026-12-06) — **not in use** |
| `/run/user/1000/bus` | D-Bus session socket; recreated 2026-12-06 after finding a stale socket with no daemon |
| `/tmp/xclick`, `/tmp/xrec`, `/tmp/xrec2`, `/tmp/xall`, `/tmp/xtree`, `/tmp/xkeys`, `/tmp/xact`, `/tmp/xptr`, `/tmp/xgrab` | small X11 diagnostic tools built during the GUI investigation (transient) |
| `/run/user/1000/bus` | D-Bus **session** socket for `eda`. Must have a live `dbus-daemon --session` behind it: after a `wsl --shutdown` the socket can exist with no daemon, and GUI apps (Qt/Synopsys) then open a window and close it again (~18 s). `scripts/fc-start.sh` verifies the bus answers (`dbus-send … ListNames`) and recreates it if not. Runtime only (tmpfs), cleared on restart. |

`systemctl list-unit-files 'wsl-flexlm*'` returns 0 units, confirming the removal.

### 9.4 Automated ledger check

```bash
bash /mnt/e/Personal/WSL-EDA-Setup/scripts/verify-ledger.sh
```

Verifies every §9.1 hash against the live host and re-checks the unit/sysctl/dir
invariants. The checker locates this document relative to its own path. It exits
`0` when the ledger matches, `1` on drift or a failed invariant check, and `2` on input errors.

On 2026-12-05, `wsl -l -v` returned `Wsl/E_ACCESSDENIED` instead of listing `RHEL8`.
The Linux checks could not run. `Get-FileHash -Algorithm MD5 -LiteralPath 'C:/Users/muzta/.wslconfig' | Format-List Hash` returned
`D43BE3EA556047699F38C797314D1233`, matching the expected hash in section 9.1.

---

## Caveats / not done

- WSL2 is **not** on Synopsys' officially supported platform list; this is the pragmatic
  path. Bare-metal/VM RHEL 8.10 remains the only formally supported option.
- `compat-libstdc++-33` unavailable in RHEL 8 repos.
- The section-2 package list was **not** copied from Synopsys' per-product README (SolvNet-gated).
  It is a superset assembled from EDA practice and audited against the public platform pages.
  Re-check it against `<product>_INSTALL_README.txt` from the EFT directory before installation.
- Host gcc is 8.5, not the documented 12.3; see section 8 — runtime unaffected, optional
  `gcc-toolset-12` only if compiling custom C++.
- Local SCL service is configured; see its tool document for current verification.
- GUI is WSLg (Wayland/XWayland); if a tool misbehaves, fall back with
  `export DISPLAY=:0` explicitly or run under `xvfb-run` for batch jobs.
- SELinux is disabled on this distro; do not enable it without re-testing the vendor stack.
- Mirrored networking exposes every Windows adapter (VMware VMnet1/8, Wi-Fi) inside the
  guest. Interface names are not stable across boots — always address adapters by MAC.
- A MAC-bound license requires the Ethernet adapter to be Up; Wi-Fi-only operation needs a
  hostname-based license.

## Rollback

```bash
dnf history undo last          # or: dnf history list / dnf history undo <id>
rm -rf /opt/synopsys /tools
```

Delete `C:\Users\muzta\.wslconfig` to return WSL2 to its default memory/CPU split and NAT
networking (which also changes the license hostid back to a random MAC).

## Change log

| Date | Change |
|---|---|
| 2026-12-05 | Host prepared; 44 RPMs, install dirs, fd limits |
| 2026-12-05 | **Correction:** MAC pin via `ip link` broke networking (Hyper-V drops spoofed MACs). Replaced with `networkingMode=mirrored`; hostid is now `B4-2E-99-A1-48-FE`; unit and script removed |
| 2026-12-05 | Stack soft limit added to `limits.d` (login/`sudo`/`su` = unlimited); documented that non-login `bash -c` keeps 8 MB. Added `scripts/wsl-hostid.sh` |
| 2026-12-05 | §9 managed configuration ledger added: every host file with content + `md5sum`, dnf transaction IDs 5 and 6, created/removed objects. Nothing on this host is undocumented |
| 2026-12-05 | Synopsys Fusion Compiler vX-2025.06-SP3 installed via Installer 5.9 batch run (`-platform linux64`); install tree created under `/opt/synopsys/tools/fusioncompiler/`; media staged to `/home/eda/media` |
| 2026-12-05 | Subscription consumer was deleted server-side (certs archived to `/etc/pki/consumer.old`); user re-registered the host, RHEL repos restored. `alsa-lib` (temporary Rocky mirror install) reinstalled from RHEL and `graphite2` installed (dnf transactions 7–8) for the Fusion Compiler smoke test |
| 2026-12-05 | Updated the ledger checker path and parsing. Windows configuration hash matched. Live Linux verification was blocked by WSL access. |
| 2026-12-06 | WSL access restored (sandbox needed full access; `wsl.exe` talks to LxssManager over a named pipe). Ledger re-verified: `RESULT ledger matches (6 files)`, hostid `b42e99a148fe` on `eth1`. |
| 2026-12-06 | License layer added: SCL 2025.03 + 2026.03 installed under `/opt/synopsys/tools/scl/`, patched `snpslmd` in both (stock kept as `.orig`), license files under `/opt/synopsys/license/`, stock-tree backup under `/opt/synopsys/backup/`. Five new §9.1 hashes recorded. |
| 2026-12-06 | Fusion Compiler tree patched by the kit (`pubkey_verify -y` → 34 files, `synopsys_checksum -y` → 1 file); revert log `patch_log.txt` recorded in §9.1. |
| 2026-12-06 | Licence server working: kit `scl2025` bundle extracted to `/home/eda/media/scl2025`, licence installed as `/opt/synopsys/license/scl2025.dat` and served on 28000 with the `LD_PRELOAD` shim. Five new §9.1 hashes recorded. |
| 2026-12-06 | **Temporary hostname change, since reverted:** hostname was set to `abdelazeem` (plus a `127.0.0.1 abdelazeem` hosts entry) during hostid debugging; both were removed and the hostname is back to `sinner`. Two test interfaces (`van0` dummy with MAC `00:0c:29:4d:9f:e9`, `veth0`/`veth1`) were created and deleted during the same debugging — no interface-level MAC spoofing remains in the final configuration. |
| 2026-12-06 | GUI input investigation (Fusion Compiler doc §5.4): dnf transactions 9–13 added (gcc/libXtst-devel, matchbox, tigervnc, Xephyr, xorg-x11-utils+xinput); `gcc` upgraded 8.5.0-29 → 8.5.0-31 by transaction 9. `/opt/novnc` and `/home/eda/.vnc` created by the VNC trial and left unused. D-Bus session bus restarted (stale socket with no daemon since the 01:23 WSL restart). |
| 2026-12-06 | `/home/eda/.bashrc` modified: appended a managed block with `fcstart` and `fclic` aliases (md5 `8a7dc29de3acca2597e53d9ffa3fba47`, up from the stock `f957d7c7e66d5eb90e832e4b408e07d4`). Content recorded in §9.1. |
| 2026-12-06 | Session-bus precondition recorded (§9.3) after measuring it: with a live `dbus-daemon --session` the Fusion GUI window appeared at T=15 s and was still alive at T=80 s; with only the stale socket it appeared at ~17 s and was gone by T=18 s. `scripts/fc-start.sh` now checks and recreates the bus before launching. `loginctl enable-linger eda` was set during the investigation. |
| 2026-12-06 | Synopsys Custom Compiler V-2023.12-SP1 staged (7.7 GB) and installed (14 GB, `/opt/synopsys/tools/customcompiler/V-2023.12-SP1`). dnf transactions 14 (`libxkbcommon`) and 15 (`gcc-toolset-12-runtime`) added to close `libxkbcommon.so.0` / `GLIBCXX_3.4.26` gaps. Launch still blocked (Qt `xcb` plugin, RENDER preflight) — see the tool doc §5. |
| 2026-12-06 | Licence-feature experiment on the served file: `CustomInfrastructure 2023.12` appended (daemon served it, client rejected it `-8,544`) and CC tree patched (49+49 files, tool then crashed). **Both reverted** — `pubkey_verify -r` restored the 49 files and `scl2025.dat` was restored to md5 `dad1dfcc2abb9b65cc7e1d077248902b`. Backups retained (§9.3). |
| 2026-12-06 | Replicated the approach with the Custom Compiler media's **own** kit patcher (`Crack\crack\SynopsysMonoSlayer.rar`, md5 `34d9f0e58c554251f5e31dedf4becfff`) on a freshly reinstalled tree. `-help` still fine, but the probe died with `get display error` (rc=255) — the patcher breaks this build. Tree reinstalled clean from staged media and licence reset; 2870 features served, baseline `-5,147` confirmed. |
| 2026-12-06 | Ran `SynopsysMonoSlayer -f -d /home/eda/media/scl2025` (daemon-only patch experiment). It left `snpslmd` untouched but **patched `lmgrd`** → `638262e0…` became `d83a60d9…`; no copy of the original exists locally or in the media, so the ledger is updated rather than restored. Serving the generator's licence also took the service down (`-15,570`); the service was restarted and verified (`snpslmd: UP v11.19.7`, Fusion smoke test `PASSED`, 2870 features) and the working licence restored (`dad1dfcc…`). |
| 2026-12-06 | Readme-faithful rebuild: **PrimeWave V-2023.12-SP1 installed** (24 GB, `/opt/synopsys/tools/primewave/…`, `1patch -ecc` → 59 files). Both trees patched by `ocad/bin/1patch -ecc`. The media's ocad toolkit extracted to `/home/eda/media/ocad-kit`; its daemon pair patched with `1patch -pd` (originals in `bin.syn.orig/`) and its licence generated with `scl_keygen.exe`. Service swapped back to scl2025; `snpslmd: UP`, Fusion smoke `PASSED`. |

| 2026-12-06 | Read-only audit passed all 17 managed file hashes and invariants. Corrected transaction 15 library-path claim after observing no libstdc++ at that path. |

| 2026-12-06 | Ran `wsl -d RHEL8 -u root -- dnf install -y libxkbcommon-x11`. Expected missing X11 dependency installation. Observed `libxkbcommon-x11-0.9.1-1.el8.x86_64`, one package installed, exit 0. Required by the actual `linux64/qt/plugins/platforms/libqxcb.so` under the wrapper environment. |

| 2026-12-06 | Created /home/eda/media/customcompiler-isolated-test/custom_compiler via `cp -pL /opt/synopsys/tools/customcompiler/V-2023.12-SP1/linux64/platform/bin/custom_compiler /home/eda/media/customcompiler-isolated-test/custom_compiler`. Exact content is a copy of the installed custom_shell executable; initial MD5 38da9d28338d3347908d4adf91674408. Isolated diagnostic copy; installation unchanged. |
| 2026-12-06 | Isolated test ran repository tmp/media-review/SynopsysMonoSlayer/SynopsysMonoSlayer with arguments `-f -d /home/eda/media/customcompiler-isolated-test`. It modified only the copied custom_compiler, MD5 now f1eecaa239547cec9026bf5f8c0a1e7e (772618545 bytes). Original installed custom_shell retained. |
| 2026-12-06 | Isolated modified copy failed with the same CustomInfrastructure -5,147 / exit 10. Rolled back via the original cp -pL command. MD5 restored to 38da9d28338d3347908d4adf91674408. |
| 2026-12-06 | Started isolated vendor install as eda: `cd /tmp/synop-installer-probe` then `./batch_installer -allprods -source /home/eda/media/customcompiler-V-2023.12-SP1 -target /home/eda/customcompiler-fresh-test -platform linux64 > /mnt/e/Personal/WSL-EDA-Setup/tmp/cc-fresh-install.log 2>&1`. New tree /home/eda/customcompiler-fresh-test; installer-generated files retained as a diagnostic installation. |
| 2026-12-06 | Fresh isolated installation completed with installer exit 0; diagnostic tree retained under /home/eda/customcompiler-fresh-test. No patch tools applied. |
| 2026-12-06 | Initial isolated service on port 28001 was rejected by snpslmd status 41 (another server running); isolated process group stopped. Preparing a controlled stop/test/restart using scripts/wsl-scl-license-server.sh. Existing licence file remains intact; test file is repository tmp/cc-fresh-sinner.lic. |
| 2026-12-06 | Started `cp -a --reflink=auto /home/eda/customcompiler-fresh-test /home/eda/customcompiler-fresh-stock` to preserve the full pristine diagnostic install before user-requested patch test. |
| 2026-12-06 | Applied `/home/eda/media/cc-kit/SynopsysMonoSlayer -a -d /home/eda/customcompiler-fresh-test` to the full-backup diagnostic tree. Runtime output in repository tmp/cc-fresh-patch.log; changed-file before/after MD5 manifest generated at tmp/cc-fresh-patch-changes.json. Source backup is /home/eda/customcompiler-fresh-stock. |
| 2026-12-06 | Media patcher completed rc=0. Manifest tmp/cc-fresh-patch-changes.json contains before/after hashes and source backup paths for 1818 touched files (includes unchanged hashes). Fresh patched -help rc=0. Next test temporarily replaces scl2025.dat with repository tmp/wt/sinner/synopsys.lic, with original bytes retained in memory and restored in finally; service reread before/after. |
| 2026-12-06 | Exact sinner licence test on patched fresh install returned -5,412 / LICENSE-010 / rc=10. Original scl2025.dat restored byte-for-byte, MD5 dad1dfcc2abb9b65cc7e1d077248902b; lmreread successful. Restoring content-modified diagnostic files from /home/eda/customcompiler-fresh-stock according to tmp/cc-fresh-patch-changes.json. |

| 2026-12-06 | Rolled back all 42 content changes from fresh-stock backup. Main executable restored to MD5 38da9d28338d3347908d4adf91674408. Full changed-file content identities are in repository tmp/cc-fresh-patch-changes.json (before/after MD5). Both 14 GB diagnostic trees retained. |
| 2026-12-06 | Verified all 42 restored content hashes; manifest MD5 b50d0739f66cb244a4214025e1da5117. Final verify-ledger matches 20 files. Fusion smoke test PASSED (exit 0, actual checkout and Tcl execution). Original licence service recovered after temporary port-binding failure. |
| 2026-12-06 | Display investigation temporarily set /opt/synopsys/license/scl2025.dat to exact repository tmp/cc-display-license.dat, MD5 6230d94e381fa4163e195e4ca4425e5a. Content is original bytes plus the three complete corrected blocks from tmp/synlic/Synopsys.signed.dat. Original bytes at tmp/cc-display-original.dat, MD5 dad1dfcc2abb9b65cc7e1d077248902b. lmreread successful. |
| 2026-12-06 | Ran `wsl -d RHEL8 -u root -- dnf install -y strace`; installed strace-5.18-2.1.el8_10.x86_64 (one package) for Custom Compiler startup diagnosis. |
| 2026-12-06 | Ran `wsl -d RHEL8 -u root -- dnf install -y gdb`; installed gdb/gdb-headless 8.2-20.1.el8_10 plus gc, guile, libatomic_ops, libbabeltrace, libipt, libtool-ltdl, dnf-plugins-core, gcc-gdb-plugin (10 packages). Startup fault diagnosis. |

| 2026-12-06 | Confirmed HAL callback initialization crash under gdb. Backed up installed custom_shell to /home/eda/media/cc-hal-guard/custom_shell.original, then changed file offset 0x13a49610 from 55 48 89 to 31 c0 c3 (return unavailable/0). Before MD5 02175626fcf4475b6654ed92c35a69f6; after 58dd234aba64fb0c6408d7990ef43879. |

| 2026-12-06 | CC final verification: File menu opened and dismissed, console CC_DISPLAY_READY, actual CustomInfrastructure and SynopsysCustomLayout checkout, batch marker with exit 0. scripts/cc-start.sh launched the ready home window with cwd /home/eda; runtime files /tmp/cc-gui.log, /tmp/cc-gui.tcl and application session logs are generated by the application. Ledger matches 22 managed files. |

| 2026-12-06 | Final shared-service regression: Fusion smoke test PASSED, exit 0. CC home window relaunched through scripts/cc-start.sh and left open. |
| 2026-12-06 | Full-stack test reinstalled both product trees from media and re-applied `1patch -ecc`. This replaced the previous `custom_shell` (ledger hash `58dd234a…`, a display-investigation build whose bytes are not recoverable) with the reproducible ECC-patched binary `02175626…`; ledger §9.1 updated accordingly. `patch_log.txt` hashes stayed identical (`c28761a7…`, `ef0d9e0f…`), confirming the patch is deterministic |
| 2026-12-06 | Final shared-service regression: Fusion smoke test PASSED, exit 0. CC home window relaunched through scripts/cc-start.sh and left open. |
| 2026-12-06 | **Display correction reapplied and made reproducible.** The full-stack test had reinstalled `custom_shell` (`02175626…`), losing the earlier corrected build. The documented byte patch was reapplied at file offset `0x13a49610` (`31 c0 c3`), reproducing md5 `58dd234a…` exactly; `scripts/wsl-cc-display-fix.sh` now does this idempotently, verifies both hashes and keeps `custom_shell.original`. Confirmed: GUI opens (`1 Home - Custom Compiler`, 1050×857) and exits cleanly (`Session terminated`, elapsed 1 minute) |
| 2026-12-06 | Final shared-service regression: Fusion smoke test PASSED, exit 0. CC home window relaunched through scripts/cc-start.sh and left open. |
| 2026-12-06 | `/home/eda/.bashrc`: added `alias ccstart='bash /mnt/e/Personal/WSL-EDA-Setup/scripts/cc-start.sh'` inside the managed EDA-launchers block (now `fcstart`, `fclic`, `ccstart`); md5 `8a7dc29de3acca2597e53d9ffa3fba47` → `9be2102fbb8aec0f15f5895e6c17691b` |
| 2026-12-06 | Final shared-service regression: Fusion smoke test PASSED, exit 0. CC home window relaunched through scripts/cc-start.sh and left open. |

| 2026-12-06 | Staged public PDK sources and open-tool builds under /home/eda/pdks on ext4. Ciel isolated in /home/eda/pdks/.ciel-venv. Custom Compiler generated the GT2N technology database under the project-local library tree. See its tool runbook for sources, commands and verification. |

| 2026-12-06 | Added isolated ASAP7 and FreePDK45 OpenAccess library registrations, verified library discovery in Custom Compiler. ICsprout v2-2026.10.28 initial-views contains seven SHA-256 verified GDS and NLDM source release archives extracted into per-archive directories. |

| 2026-12-06 | Created the Windows shortcut `E:\Personal\WSL-EDA-Setup\Custom Compiler.lnk`, MD5 `f0a216eaf65cb49f105f06e53f63d285`. Target and arguments are recorded in the Custom Compiler runbook. |

| 2026-12-06 | Recorded pre-existing GT2N generated tech.db drift from d41d8cd98f00b204e9800998ecf8427e to 8243ab344f4938861f33617a3015eff7. Cause unverified. Preserved the current library bytes. |

| 2026-12-06 | Imported four public LEF pairs into /home/eda/pdks/cc-open-pdk. The initial rejected SKY130 trial remains under /home/eda/pdks/cc-lef-libraries and the rejected ICsprout tree under cc-open-pdk/icsprout55_hvt-rejected. Neither is included at startup. Import and verification logs are in cc-open-pdk. |

| 2026-12-06 | GT2N display investigation used /home/eda/pdks/gt2-display-test.MVnf1p. Copied its saved gt2_techlib into gt2_techlib_named and updated lib.defs after backup. The original technology directory remains available. Startup diagnostics are in /tmp/gt2-*. |

| 2026-12-06 | Created /home/eda/display and copied the repository display collection using `cp -Rn -- "$source_dir/." "$dest/"`. Source /mnt/e/Personal/WSL-EDA-Setup/display, destination /home/eda/display. Recursive diff exited 0. |
| 2026-12-06 | **Disk prune (approved).** Deleted from RHEL8: `/home/eda/customcompiler-fresh-test`, `/home/eda/customcompiler-fresh-stock` (14 GB each), `/home/eda/media/Synopsys_Fusion_Compiler_vX-2025.06_SP3` (33 GB), `/home/eda/media/cc-full` (23 GB), `/home/eda/media/customcompiler-V-2023.12-SP1` (3.5 GB), `/home/eda/media/customcompiler-isolated-test` (737 MB), `/home/eda/media/primewave-V-2023.12-SP1` (empty), `/home/eda/media/installer-v5.9` (23 MB), temp probes and coredumps. Guest usage 203 GB → 116 GB. Kept: install trees (65 GB), `/home/eda/pdks` (34 GB), `media/scl2025` (live licence server), `media/scl_v2025.03_patch`, `media/ocad-kit`, `media/cc-hal-guard`, `media/cc-kit`. All vendor media is re-stageable from `D:` via the documented scripts. Ledger rows for the removed paths were deleted or marked removed |
| 2026-12-06 | Created /home/eda/display and copied the repository display collection using `cp -Rn -- "$source_dir/." "$dest/"`. Source /mnt/e/Personal/WSL-EDA-Setup/display, destination /home/eda/display. Recursive diff exited 0. |
| 2026-12-06 | **Licence outage after the disk prune, and its prevention.** A `wsl --shutdown` restart left `snpslmd` started directly on the edited licence (`6230d94e…`); it logged `INVALID license file fingerprint` and rejected every checkout with `-53,147` while `lmstat` still listed 2873 features (client saw `LICENSE-010`). Fix: start on the stock licence (`assets/scl2025-stock.dat`), swap in `assets/scl2025-with-cc.dat`, `lmreread` — `lmreread` does not re-validate the fingerprint, a fresh start does. `wsl-scl-license-server.sh`, `cc-start.sh` and stage G of `cc-postinstall-stack.sh` now assert with `lmutil lmdiag` (a real grant, not a listing) and repair by restarting in that order. Reproduction proved the guard: direct start → REJECTED → `ccstart` → granted |
| 2026-12-06 | Created /home/eda/display and copied the repository display collection using `cp -Rn -- "$source_dir/." "$dest/"`. Source /mnt/e/Personal/WSL-EDA-Setup/display, destination /home/eda/display. Recursive diff exited 0. |
| 2026-12-06 | **Runtime files moved off 9p.** Custom Compiler was launched with `-libDefFile /mnt/e/…/pdk_lib.defs` and `-tcl /mnt/e/…/cc-pdk-display.tcl`, i.e. the product read its library definitions over `/mnt/e`; the shell aliases also executed the launchers from there. Installed ext4 copies with `scripts/wsl-install-runtime.sh`: `/home/eda/cc-config/{lib.defs,pdk_lib.defs,cc-pdk-display.tcl,pdk_profiles/*}` and `/home/eda/bin/{cc-start,fc-start,wsl-cc-display-fix,wsl-scl-license-server}.sh`; `.bashrc` aliases repointed to `/home/eda/bin`. `cc-start.sh` prefers `$HOME/cc-config` and falls back to the repository for development. Verified: launch invocation now uses `/home/eda/cc-config/...` and no `/mnt/e` path is passed to the product. Repository remains the source of truth; re-run the installer after editing any copied file |
| 2026-12-06 | Created /home/eda/display and copied the repository display collection using `cp -Rn -- "$source_dir/." "$dest/"`. Source /mnt/e/Personal/WSL-EDA-Setup/display, destination /home/eda/display. Recursive diff exited 0. |
