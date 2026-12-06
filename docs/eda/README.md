---
doc: index
scope: eda-environment
status: active
last-updated: 2026-12-06
---

# EDA Environment — Master Setup Guide

> Step-by-step reproduction of this whole environment (prerequisites, stack scripts, verification
> gates, script reference) lives in the repository root: [README.md](../../README.md).

One Windows workstation, one WSL2 Linux host, several EDA vendors. This file is the
**index and the end-to-end flow**. Every tool also has its own document — that is a hard
requirement, not a preference.

**Host:** WSL2 distro `RHEL8` (Red Hat Enterprise Linux 8.10) · 16 vCPU · 24 GB RAM ·
8 GB swap · 944 GB ext4 · systemd · WSLg · SELinux disabled.

---

## 1. Document map

| Document | Covers | Vendor | Version | Status |
|---|---|---|---|---|
| [00-host-wsl-rhel8.md](00-host-wsl-rhel8.md) | host platform, resources, hostid, limits, GUI, **§9 mutation ledger** | — | RHEL 8.10 | `verified` |
| [synopsys-scl-2026.03.md](synopsys-scl-2026.03.md) | Common Licensing (SCL) | Synopsys | 2026.03_USL_1.0 | `installed` (daemon not usable) |
| [synopsys-scl-2025.03.md](synopsys-scl-2025.03.md) | Common Licensing (SCL) — serving, `LD_PRELOAD` shim | Synopsys | 2025.03 | `verified` |
| [synopsys-custom-compiler-V-2023.12-SP1.md](synopsys-custom-compiler-V-2023.12-SP1.md) | Custom Compiler | Synopsys | V-2023.12-SP1 | `verified` (licence checkout + GUI home window) |
| [synopsys-primewave-V-2023.12-SP1.md](synopsys-primewave-V-2023.12-SP1.md) | PrimeWave Design Environment (companion to Custom Compiler) | Synopsys | V-2023.12-SP1 | `installed` (not yet launched) |
| [synopsys-fusion-compiler-vX-2025.06-SP3.md](synopsys-fusion-compiler-vX-2025.06-SP3.md) | Fusion Compiler | Synopsys | X-2025.06-SP3 | `verified` (licence checkout, batch Tcl, interactive GUI and mouse input) |
| [cadence-virtuoso-ic25.1.md](cadence-virtuoso-ic25.1.md) | Virtuoso Studio | Cadence | IC25.1 (25.10.060) | `prepared` (media pending) |
| [_TEMPLATE-tool.md](_TEMPLATE-tool.md) | skeleton for a new tool doc | — | — | — |
| [90-license-diagnostics.md](90-license-diagnostics.md) | licence troubleshooting methodology: layer model, error-code table, order of operations | — | FlexLM/FlexNet | `active` |

**Status vocabulary**

| Status | Meaning |
|---|---|
| `planned` | requirements known, nothing applied |
| `prepared` | host-side changes applied, vendor media/license still missing |
| `installed` | installation completed, with full GUI, batch, or license checkout verification pending |
| `verified` | smoke test passed, license checked out, GUI confirmed |
| `broken` | known failure recorded, workaround documented or open |

---

## 2. Golden rules

1. **One document per tool.** `docs/eda/<vendor>-<tool>-<version>.md`. Never merge two
   tools into one file, never leave a tool's setup only in chat history.
2. **Same-turn updates.** Any change to a tool — package, sysctl, ulimit, env var, license,
   workaround, version bump — updates that tool's document in the same turn, including
   `last-verified` and the change log.
2a. **Every system mutation is recorded.** Every file written/modified/deleted, package
   transaction, service change, sysctl, limit, and network/`wslconfig` edit goes into
   `00-host-wsl-rhel8.md` §9 with its exact content and an `md5sum`. If it is not in the
   ledger, it did not happen — undo it or document it before continuing. Re-check the
   `md5sum`s on every revisit; documented state and real state must never disagree.
3. **Index stays current.** New, renamed, or re-statused tool docs get a row in the table above.
4. **Host facts live once.** OS, RAM, CPU, hostid, limits, sysctls, GUI plumbing belong in
   `00-host-wsl-rhel8.md`. Tool docs link to it rather than restating it.
5. **Commands verbatim.** Copy the command that actually ran, not a cleaned-up version.
   Record expected vs observed output.
6. **Cite or label.** Every requirement cites a vendor source (URL, README path, or
   `checkSysConf` output). Anything inferred is marked `inferred`.
7. **Vendor validator is the truth.** Synopsys: installer prerequisite check. Cadence:
   `checkSysConf <product>`. Siemens: `mlnxlnd`/`checkSysConf` equivalents. Our package
   lists are supersets until the vendor tool confirms them.

---

## 3. End-to-end flow

```
0. Host readiness        → docs/eda/00-host-wsl-rhel8.md        (once, shared)
1. Vendor requirements   → public platform pages + product README in media
2. Media staging         → copy to ext4 (/home or /opt), never /mnt/d
3. Vendor validator      → run BEFORE fixing anything (baseline gap list)
4. Package + kernel prep → per-tool doc, section "Gaps"
5. Installer             → as non-root user, target on ext4
6. License               → node-locked hostid or served port@host
7. Environment           → env vars in shell rc, per-tool doc
8. Smoke test            → launch GUI + batch run, record output
9. Documentation         → tool doc + index row + change log
```

### Step 0 — Host readiness (shared, do once)

Already complete and verified: see [00-host-wsl-rhel8.md](00-host-wsl-rhel8.md).
Summary of what it guarantees:

- RHEL 8.10 userspace, glibc 2.28, systemd as PID 1
- 24 GB RAM / 16 vCPU / 8 GB swap via `C:\Users\<you>\.wslconfig`
- ext4 root with ~944 GB free; `/opt/synopsys`, `/tools` owned by `eda`
- `networkingMode=mirrored`; license hostid `B4-2E-99-A1-48-FE` (physical Ethernet), stable across reboots
- Motif, X11 client libs, Mesa GL/GLU, `ksh`/`tcsh` (`/bin/csh → tcsh`), `libnsl`,
  `lsb_release`, X11 + DejaVu fonts, `iproute`
- `nofile` 65536 soft / 1048576 hard
- WSLg: `DISPLAY=:0`, X socket live, `hostname -f` → `sinner.localdomain` over IPv4

### Steps 1–9 — Per tool

Follow the tool's own document. Each one has: requirements vs host, gap list, exact
commands, installer flow, environment, verification, known issues, change log.

---

## 4. Shared pitfalls (all vendors)

| Pitfall | Why it bites | Rule |
|---|---|---|
| Installing to `/mnt/d` | 9p mount: slow, no reliable locking/permissions | install and stage media on ext4 only |
| Random WSL MAC | node-locked FlexLM licenses die every restart | `networkingMode=mirrored` gives permanent adapter MACs (host doc §4). **Do not pin the MAC with `ip link`** — Hyper-V drops spoofed MACs and networking dies |
| WSL2 unsupported by vendors | OS-check warnings, no support tickets | record warning + bypass env var per tool |
| Too few file descriptors | EDA tools exhaust 1024/10240 quickly | 65536 soft (host doc §8) |
| `libnsl.so.1` absent | RHEL 8 ships `libnsl2` only | `libnsl` installed |
| Replacing a tool's bundled `libstdc++` | breaks sibling tools sharing the tree | never; use `LD_LIBRARY_PATH`/wrapper instead |
| WSLg + Motif rendering | blank windows, `BadMatch` | try `XLIB_SKIP_ARGB_VISUALS=1`, then `LIBGL_ALWAYS_SOFTWARE=1` |
| `vm.max_map_count` 65530 | mmap-heavy layout/DRC work fails | raise to 262144 (per-tool doc records when) |
| Kernel 6.18 vs vendor whitelist | spurious "unsupported configuration" | vendor-specific bypass, documented per tool |
| Guessing a GUI launch method | hours lost debugging a *working* GUI as broken (2026-12-06) | read `<tool> -help` + vendor man pages first; prove one working launch and one working click before instrumenting anything (AGENTS.md "Debugging discipline") |
| Launching a Synopsys GUI detached (`nohup`/`setsid`, no TTY) | window renders but ignores every click | run it under a terminal: `setsid -f xterm -iconic -e <tool> -gui` — see the tool doc's §4/§5.4 |
| Killing the wrapper instead of the GUI binary | `pkill -f fc_shell` leaves `dgcom_exec` and its windows alive; stale windows swallow clicks | kill/verify the real binary, confirm zero windows, one instance only |
| Stale D-Bus session socket | `/run/user/$UID/bus` exists with no daemon → Qt/Synopsys GUIs appear then close (~18 s) | verify a `dbus-daemon --session` answers before launching (host doc §9, AGENTS.md rule 6) |
| "It works" from one screenshot | two retracted claims in one session | verify with a check that exits 0/1 and paste its output |

---

## 5. Adding a new tool — checklist

- [ ] Copy `_TEMPLATE-tool.md` → `docs/eda/<vendor>-<tool>-<version>.md`
- [ ] Fill frontmatter: vendor, tool, version, status `planned`
- [ ] Record supported platforms + link to the vendor page
- [ ] Record the vendor validator command and its baseline output
- [ ] Add the row to the document map above
- [ ] Apply changes; update the "Gaps" table as each item closes
- [ ] Record license model (node-locked hostid vs served) and env vars
- [ ] Run the smoke test; paste actual output
- [ ] Set status `verified`, update `last-verified`, add a change-log entry

---

## 6. Scripts

| Script | Purpose |
|---|---|
| `scripts/wsl-eda-prep.sh` | RHEL 8 runtime packages + install dirs + fd limits (shared baseline) |
| `scripts/wsl-hostid.sh` | print interface MACs / current license hostid candidates |
| `scripts/verify-ledger.sh` | verify host doc §9 mutation ledger against live files (md5 + invariants) |
| `scripts/wsl-synopsys-deps.sh` | install Synopsys Fusion Compiler vX-2025.06-SP3 runtime dependencies (RHEL 8 / WSL2) |
| `scripts/wsl-synopsys-install.sh` | run Synopsys Installer 5.9 batch install for Fusion Compiler vX-2025.06-SP3 |
| `scripts/wsl-scl-install.sh` | install SCL 2025.03 from the kit's patched zip and swap in the patched `snpslmd` |
| `scripts/wsl-scl-license-server.sh` | start/stop/status the working licence server (kit `scl2025` bundle, `LD_PRELOAD` shim, port 28000) |
| `scripts/wsl-scl-smoke-test.sh` | license checkout + `fc_shell` batch smoke test; exits 0 only on a real pass |
| `scripts/x11-window-resize.sh` | resize an X window directly (`XResizeWindow`) — the working way to change size under WSLg, where dragging the Windows frame corrupts the window |
| `scripts/x11-window-sync.sh` | watcher that keeps an app's X window matched to its WSLg frame, so drag-resizing re-lays out instead of corrupting the window |
| `scripts/cc-start.sh` | Launch the verified Custom Compiler home window through xterm; checks the service, required feature, and existing process |
| `scripts/fc-start.sh` | launch the Fusion Compiler GUI at its home/start screen (starts the licence server if needed, refuses a second instance). Also available as the `fcstart` shell alias, with `fclic` for licence status |
| `scripts/wsl-customcompiler-stage.sh` | stage the Custom Compiler media from 9p to ext4 and verify CRC (`cksum`) against `checksum_info.txt` |
| `scripts/wsl-customcompiler-install.sh` | install Custom Compiler with Synopsys Installer 5.9 batch mode (lets the installer assemble `.spf.partNN`) |
| `scripts/wsl-customcompiler-feature-audit.sh` | audit whether a licence feature exists in every licence file/`.src` on the host and in what the daemon serves |
| `scripts/wsl-customcompiler-lic-probe.sh` | bounded licence probe for Custom Compiler (`FLEXLM_DIAGNOSTICS=3`), returns the FlexNet error and exit code |
| `scripts/wsl-synopsys-patch-tree.sh` | run `pubkey_verify -y` + `synopsys_checksum -y` over the Fusion Compiler tree (writes `patch_log.txt`) |
| `scripts/wsl-cc-licence-apply.sh` | apply / verify / restore the Custom Compiler licence transplant (`CustomInfrastructure`, `CustomCompiler`, `CustomDesigner`) — the working checkout recipe is in the tool doc §5.5 |

| `scripts/wsl-cc-licence-assets.sh` | persist the licence artefacts (canonical + stock + signed keygen output + keygen inputs) to `/opt/synopsys/license/assets/` with `MANIFEST.txt` — makes the licence reproducible |
The Fusion Compiler runbook documents when to use its dependency and installer scripts.
| `scripts/cc-stack-lib.sh` | shared library for the stack scripts: paths, expected hashes, and the banner/pass/fail/assert/summary helpers |
| `scripts/cc-install-stack.sh` | **install half** (stages A–E, ~30 min): preflight, media + checksums, Installer 5.9 from the `.run`, wipe, text install of both products. `--preflight` for stage A only |
| `scripts/cc-postinstall-stack.sh` | **post-install half** (stages F–I, ~1 min): `1patch -ecc` + display correction, licence transplant, tool/licence/GUI check, Fusion regression. `--from F\|G\|H\|I` |
| `scripts/cc-full-stack-test.sh` | wrapper: runs install then post-install with one verdict. `--install-only`, `--post-only`, `--preflight`, `--from <stage>`. Details: tool doc §5.6 |

| `scripts/wsl-cc-display-fix.sh` | apply/verify the legacy-HAL display correction to `custom_shell` (offset `0x13a49610` → `31 c0 c3`), idempotent, keeps the original binary. Required for the GUI to open; part of test stage F |
---

## 7. Change log

| Date | Change |
|---|---|
| 2026-12-05 | Host prepared and verified; docs split into per-tool layout; Synopsys doc `prepared`; Cadence doc `planned` |
| 2026-12-05 | MAC-pin approach abandoned after it broke networking (Hyper-V drops spoofed MACs); switched to mirrored networking, hostid `B4-2E-99-A1-48-FE` |
| 2026-12-05 | Cadence gap set applied (5 packages, `vm.max_map_count`, stack limit) → doc `prepared` |
| 2026-12-05 | Host doc §9 mutation ledger added (file contents + `md5sum`, dnf transaction IDs, created/removed objects); ledger rule added to `AGENTS.md`, this README, and the `eda-setup` skill |
| 2026-12-05 | `scripts/verify-ledger.sh` added: parses §9.1, re-hashes live files, checks wsl-flexlm/unit + sysctl + dir invariants; verified it exits 1 on drift, 0 on clean |
| 2026-12-05 | Synopsys Fusion Compiler vX-2025.06-SP3: media downloaded + checksum-verified, staged to `/home/eda/media`, batch install via Installer 5.9 (`-platform linux64`) → dependency check passed, install finished; tool doc status → `installed` |
| 2026-12-06 | Ledger re-verified against the live host (`RESULT ledger matches`, hostid `b42e99a148fe`); WSL access needed full sandbox permission (named-pipe IPC to LxssManager) |
| 2026-12-06 | Licensing layer created: SCL 2025.03 + 2026.03 installed, kit `snpslmd` swapped in both, license generated for this hostid and served on 30000. Daemon still refuses it (`SSS features are garbled`), checkout fails `-8,523`/`-114,582`. New docs `synopsys-scl-2025.03.md` (`broken`) and `synopsys-scl-2026.03.md` (`installed`) |
| 2026-12-06 | Fusion Compiler tree patched with the kit (`pubkey_verify -y` → 34 files, `synopsys_checksum -y` → 1 file); revert log `patch_log.txt` |
| 2026-12-06 | **Licensing solved and smoke test passed.** Root cause of every earlier failure: the licence `SSS` block binds the hostid, so rewriting `SERVER` or regenerating the licence broke it. The kit's `scl2025` bundle avoids it with an `LD_PRELOAD` shim on `ioctl(SIOCGIFHWADDR)` (hostid `0242ac110002`), licence retargeted by hostname only. `lmstat` → `snpslmd: UP v11.19.7`; `fc_shell` → `Version X-2025.06-SP3`, Tcl executed, exit 0. SCL 2025.03 doc → `verified` |
| 2026-12-06 | ~~GUI: this build does not act on pointer buttons under WSLg~~ — **retracted**: the clicks failed because the GUI was launched from a detached Tcl script (no TTY, `gui_start` instead of `-gui`) with stale `dgcom_exec` instances still alive. With the native launch the GUI takes mouse input normally (§5.4). The whole detour is catalogued as anti-patterns in the Fusion doc §5.7 |
| 2026-12-06 | Fusion Compiler native GUI verified on WSLg. The user confirmed working mouse input. The repeatable launch command and File-menu test are in the [Fusion Compiler runbook, §5.4](synopsys-fusion-compiler-vX-2025.06-SP3.md#54-working-wslg-mouse-input-verified-2026-12-06). |
| 2026-12-06 | **Post-mortem recorded so it cannot repeat:** `AGENTS.md` gained a binding "Debugging discipline" section (read `-help` first; prove one launch + one click before instrumenting; GUI tools need a TTY; kill the real binary `dgcom_exec`; one instance; live session bus; never claim success from a screenshot; bound the loop). Fusion doc §5.7 lists every launch anti-pattern that was actually committed. `scripts/fc-start.sh` now enforces licence → single instance → session bus → terminal launch |
| 2026-12-06 | Added [90-license-diagnostics.md](90-license-diagnostics.md): the efficient order for licence failures — six-layer model, error-code → layer table (`-15,570`, `-7,10015`, daemon `exit 255`, `-114,582`, `-8,523`), cheapest-first procedure (`lmstat` → `sssverify` → `FLEXLM_DIAGNOSTICS` → configuration → exit-code gate), and the measured time-wasters |
| 2026-12-06 | [synopsys-scl-2025.03.md](synopsys-scl-2025.03.md) §4.1 added: the kit's `pubkey1.6` readme steps cross-checked against what was actually performed — SCL-tree patching found no patch points (0/40 files), the keygen output was rejected by the daemon, the working mechanism came from the undocumented `scl2025` bundle, and the one consistently useful tip was `FLEXLM_DIAGNOSTICS=10` |
| 2026-12-06 | **Readme-faithful rebuild + media kit path.** Custom Compiler reinstalled **together with PrimeWave** (14 GB + 24 GB) per the vendor readme (md5 3/3, cksum 5/5), both trees patched with the media's `ocad/bin/1patch -ecc` (49 + 59 files). Licence generated with the kit's `scl_keygen.exe` for hostid `b42e99a148fe`, port 2700, with `CustomInfrastructure` added to the src (2850 features, all signed) → the kit's own `snpslmd` v11.14.1.3 lists the feature but denies it: `The SSS features are garbled` / `DENIED … excluded by SSS`. Tool still `LICENSE-010`. New doc: [synopsys-primewave-V-2023.12-SP1.md](synopsys-primewave-V-2023.12-SP1.md) |

| 2026-12-06 | Audited Custom Compiler docs and scripts. Fixed checksum failure handling, removed split-part concatenation, propagated installer failures, and recorded the open C++ runtime dependency. |

| 2026-12-06 | Custom Compiler Qt startup fixed by libxkbcommon-x11. Actual startup now fails for missing CustomInfrastructure 2023.12, FlexNet -5,147. |

| 2026-12-06 | Tested Custom Compiler supported Laker compatibility option. Existing Laker keys fail -8,544; startup remains blocked. See tool runbook. |
| 2026-12-06 | Repeated Custom Compiler licence test on a separate fresh install with media patcher applied first. Exact sinner licence still fails -5,412. Rolled back 42 files, restored service, verified Fusion smoke test and 20-file ledger. |

| 2026-12-06 | Custom Compiler display-ready and verified. Confirmed legacy HAL null-callback crash, applied backed-up three-byte unavailable-result fallback, verified mouse input, actual checkout, console Tcl and batch exit 0. Launch with scripts/cc-start.sh. |
