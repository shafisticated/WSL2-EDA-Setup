# WSL2 RHEL 8 EDA toolchain — reproducible setup

This repository documents, and partly automates, a Synopsys/Cadence EDA toolchain running on a
WSL2 `RHEL8` guest: **Fusion Compiler X-2025.06-SP3**, **Custom Compiler V-2023.12-SP1** with
**PrimeWave**, **Synopsys Common Licensing 2025.03**, a **public-PDK** layer, and a placeholder for
Cadence Virtuoso.

The goal is reproducibility: every step below has a verifiable outcome, the scripts assert those
outcomes, and every host mutation is recorded in
[docs/eda/00-host-wsl-rhel8.md](docs/eda/00-host-wsl-rhel8.md) §9.

If you are an agent working here, read [AGENTS.md](AGENTS.md) first — it defines the documentation
contract and the debugging discipline that this README assumes.

---

## 1. What is in here

| Path | Contents |
|---|---|
| [docs/eda/README.md](docs/eda/README.md) | index: one document per tool, status vocabulary, shared pitfalls |
| [docs/eda/00-host-wsl-rhel8.md](docs/eda/00-host-wsl-rhel8.md) | host runbook — OS, resources, hostid, limits, GUI plumbing, **§9 mutation ledger** |
| [docs/eda/synopsys-fusion-compiler-vX-2025.06-SP3.md](docs/eda/synopsys-fusion-compiler-vX-2025.06-SP3.md) | Fusion Compiler install, licence, GUI, resize behaviour |
| [docs/eda/synopsys-custom-compiler-V-2023.12-SP1.md](docs/eda/synopsys-custom-compiler-V-2023.12-SP1.md) | Custom Compiler install, licence recipe (§5.5), launch recipe, stack test (§5.6) |
| [docs/eda/synopsys-primewave-V-2023.12-SP1.md](docs/eda/synopsys-primewave-V-2023.12-SP1.md) | PrimeWave companion install |
| [docs/eda/synopsys-scl-2025.03.md](docs/eda/synopsys-scl-2025.03.md) | the licensing service that serves port 28000 |
| [docs/eda/synopsys-scl-2026.03.md](docs/eda/synopsys-scl-2026.03.md) | second SCL release, installed but not in use |
| [docs/eda/cadence-virtuoso-ic25.1.md](docs/eda/cadence-virtuoso-ic25.1.md) | Virtuoso — `prepared`, vendor media still missing |
| [docs/eda/90-license-diagnostics.md](docs/eda/90-license-diagnostics.md) | vendor-neutral licence troubleshooting method (layers, error codes, order of operations) |
| [docs/eda/data/scl2025-features.txt](docs/eda/data/scl2025-features.txt) | every feature name served by the licence (2873) |
| `scripts/` | idempotent host scripts — see §6 |
| `pdk_lib.defs`, `pdk_profiles/`, `display/` | PDK library sets and layer-display resources — see §8 |
| `tmp/` | small evidence snapshots cited by the docs (not runnable state) |

---

## 2. Prerequisites

| Requirement | Value used here |
|---|---|
| Windows | Windows 11 with WSL 3.0.5 / WSLg 1.0.79, kernel 6.18 |
| Guest | `RHEL8` (RHEL 8.10), systemd, mirrored networking, disk ≥ 200 GB for everything |
| User | `eda` owns `/opt/synopsys`; root available via `wsl -d RHEL8 -u root` |
| Vendor media | `D:\Downloads\Synopsys_Fusion_Compiler_vX-2025.06_SP3` and `D:\Downloads\Synopsys_Custom_Compiler_vV-2023.12_SP1` |
| Licensing | an SCL service on `28000@localhost` (set up once, §5.1) |
| Extras | `xterm`, `xorg-x11-utils`, `xinput`, `strace`, `gdb`, 65536 file descriptors |

Everything is installed to ext4 (`/opt`, `/home`). **Never install from `/mnt/*`** (9p: slow, no
locking, breaks hardlinks).

---

## 3. Repository layout and conventions

- Every host mutation is written to the ledger **before the turn ends**, with exact file content and
  `md5sum`. Drift is checked by `scripts/verify-ledger.sh`, which exits non-zero if any recorded
  hash no longer matches the host.
- Tool status follows `planned → prepared → installed → verified → broken`. Nothing is called
  `verified` without an exit-code gate in its document.
- Commands are recorded verbatim with expected-vs-observed output, not paraphrased.

---

## 4. Step-by-step: fresh host → working Custom Compiler

Two entry points exist:

```bash
# one go, with per-stage assertions (destructive: wipes and reinstalls the tool trees)
bash scripts/cc-full-stack-test.sh            # ≈33 min

# or the halves, when only one part changed
bash scripts/cc-install-stack.sh              # A–E: media → installer → both products  (≈30 min)
bash scripts/cc-postinstall-stack.sh          # F–I: patch → licence → checks → regression (≈1 min)
```

The stages, and what each one proves:

### A. Preflight (`cc-install-stack.sh`, stage A)

Checks it runs as `eda`, that `cksum/md5sum/sha256sum/awk/sed/tar/xterm` exist, that `/home` has
≥ 40 GB free, and that every expected media file is present. Fails before touching anything.

### B. Stage the media on ext4 (stage B)

```bash
# what the script does per file
ln -f "<media>/customcompiler_vV-2023.12-SP1_common.spf" /home/eda/media/cc-full/
```

Verifies the vendor checksums — md5 for Custom Compiler, `cksum` for PrimeWave — against the values
published in `customcompiler_INSTALL_README.txt`. Removes any hand-joined `.spf`: the platform
`.spf` ships as `.partNN` with **per-part text headers**, so `cat part00 part01` produces a non-tar
(see the CC runbook §2.1). The installer joins them itself.

### C. Install Synopsys Installer 5.9 (stage C)

```bash
md5sum SynopsysInstaller_v5.9.run      # 5fe916d37eecc7d86f1faab7e51c6106
sha256sum SynopsysInstaller_v5.9.run   # 74569850…17cb44a
chmod 755 SynopsysInstaller_v5.9.run
./SynopsysInstaller_v5.9.run -dir /home/eda/synopsys/installer
export PATH=/home/eda/synopsys/installer:$PATH
```

`-dir` installs the installer; `-d` only unpacks it. The distinction matters — the text `installer`
front-end only exists after `-dir`.

### D. Wipe old trees (stage D)

`rm -rf /opt/synopsys/tools/{customcompiler,primewave}` so the install is genuinely fresh.

### E. Install both products (stage E)

```bash
installer
  source: /home/eda/media/cc-full     # holds BOTH products' .spf/.partNN
  target: /opt/synopsys/tools
```

Asserts `release of product customcompiler has finished successfully` **and** the same for
`primewave`, then tree sizes (≥ 10 GB / ≥ 20 GB). PrimeWave is required: the vendor readme says the
two must match, and Custom Compiler finds PrimeWave through `PATH`.

Expected: 14 GB + 24 GB.

### F. Patch + display correction (`cc-postinstall-stack.sh`, stage F)

```bash
ocad/bin/1patch -ecc /opt/synopsys/tools/customcompiler/V-2023.12-SP1   # 49 files
ocad/bin/1patch -ecc /opt/synopsys/tools/primewave/V-2023.12-SP1        # 59 files
bash scripts/wsl-cc-display-fix.sh                                     # 3 bytes in custom_shell
```

- `1patch -ecc` is the media's own instruction for any `lmgrd` > 11.13. It is deterministic on a
  clean tree: `patch_log.txt` comes out with md5 `c28761a7…` (Custom Compiler) and
  `ef0d9e0f…` (PrimeWave). Both are asserted.
- `wsl-cc-display-fix.sh` applies the legacy-HAL correction at file offset `0x13a49610`
  (`55 48 89` → `31 c0 c3`), which makes a null HAL callback report failure instead of crashing the
  GUI. It verifies the pre-patch hash `02175626…`, refuses anything else, and keeps
  `custom_shell.original` in `/home/eda/media/cc-hal-guard/`.

### G. Licence (stage G) — see the runbook, not re-invented here

The step-by-step licence procedure, its failure map and its rollback live in
[synopsys-custom-compiler §5.5](docs/eda/synopsys-custom-compiler-V-2023.12-SP1.md). In short:
serve SCL on `28000`, then install the durable licence artefact:

```bash
bash scripts/wsl-scl-license-server.sh start        # daemon needs ~15 s
bash scripts/wsl-cc-licence-apply.sh                # apply / --verify / --restore
```

Asserts the licence md5 equals the ledger value (`6230d94e…`), 2873 features served, and that
`CustomInfrastructure`, `CustomCompiler`, `CustomDesigner` are present.

### H. Tool checks (stage H)

```bash
custom_compiler -help                                     # rc = 0
custom_compiler -gui true -batch true -command 'puts CC_SMOKE_OK' -log /tmp/cc-probe.log
```

Asserts: probe exits **0**, `CC_SMOKE_OK` appears in the tool log, and neither `FlexNet Licensing
checkout error` nor `LICENSE-010` appears in the log or stdout. (Note `grep -- pattern` — licence
error codes start with `-` and would otherwise be parsed as options.)

### I. Regression (stage I)

`scripts/wsl-scl-smoke-test.sh` — Fusion Compiler must still check out a licence and execute Tcl.
This guards the shared daemon.

### J. Launch

```bash
ccstart                                   # alias → scripts/cc-start.sh
bash scripts/cc-start.sh                  # or the long form
bash scripts/cc-start.sh -tech gt2n       # single-PDK profile (§8)
```

The launcher exports `SYNOPSYS_CUSTOM_TIMEOUT=86400` (the vendor default of 30 s makes an unattended
session close itself), applies the display fix if missing, starts the licence server if down,
refuses a second instance, launches the tool through a **"Custom Compiler console"** xterm, and
waits up to 60 s for `Home - Custom Compiler`.

---

## 5. Licensing service

### 5.1 Bring SCL up

```bash
bash scripts/wsl-scl-license-server.sh start     # lmgrd + snpslmd on 28000
bash scripts/wsl-scl-license-server.sh status    # alias: fclic
bash scripts/wsl-scl-smoke-test.sh               # exit 0 only on a real checkout
```

**Never start `lmgrd` directly on the working licence.** `snpslmd` validates the licence-file
fingerprint once, at start; the working licence is stock plus three appended feature blocks, so a
direct start logs `INVALID license file fingerprint` and then rejects every checkout with
`FlexNet -53,147` while still *listing* all 2873 features — the tool then reports a misleading
client-side `LICENSE-010`. `lmreread` does not re-validate, so the start script does:
stock licence → `lmgrd` → swap in `scl2025-with-cc.dat` → `lmreread` → `lmdiag` checkout probe.
`cc-start.sh` performs the same probe and restarts the service in that order if it ever finds the
broken state. Full explanation: CC runbook, "Licence server startup order".

The served licence is `/opt/synopsys/license/scl2025.dat`. Durable copies of every artefact used to
build it (stock licence, served licence, signed keygen output, keygen inputs) are in
`/opt/synopsys/license/assets/` with a `MANIFEST.txt` of md5s; `scripts/wsl-cc-licence-assets.sh`
re-creates that directory.

### 5.2 Diagnosing a licence failure

Follow [90-license-diagnostics.md](docs/eda/90-license-diagnostics.md): localise the layer first
(client config → transport → `lmgrd` → vendor daemon → licence content → tool), then read the error
code rather than the symptom. `scripts/wsl-customcompiler-feature-audit.sh` shows whether a feature
exists in any licence on the host and what the daemon serves.

---

## 6. Script reference

| Script | When to run it | What it guarantees |
|---|---|---|
| `scripts/cc-full-stack-test.sh` | after a change, for full evidence | runs the two halves in order; `--preflight`, `--install-only`, `--post-only`, `--from <A..I>` |
| `scripts/cc-install-stack.sh` | new host or corrupted trees | stages media, installs installer + both products, asserting checksums and sizes |
| `scripts/cc-postinstall-stack.sh` | after any patch/licence change | patch + display fix, licence, tool/GUI probe, Fusion regression |
| `scripts/cc-stack-lib.sh` | — | shared paths, expected hashes, `banner/pass/fail/assert/summary`; sourced only |
| `scripts/wsl-install-runtime.sh` | after editing anything the product reads at startup | copies `lib.defs`, `pdk_lib.defs`, `pdk_profiles/`, `cc-pdk-display.tcl` to `/home/eda/cc-config` and the launchers to `/home/eda/bin` (ext4), so the tool never reads its config over 9p |
| `scripts/cc-start.sh` | every session | licence up, display fix, single instance, console launch, window wait |
| `scripts/fc-start.sh` | Fusion sessions | same contract for Fusion Compiler (`fcstart`, `fclic`) |
| `scripts/wsl-scl-license-server.sh` | after a WSL restart | start/stop/status of the licence service |
| `scripts/wsl-scl-smoke-test.sh` | regression | exit 0 only when a licence is checked out and Tcl runs |
| `scripts/wsl-cc-licence-apply.sh` | apply/verify/rollback licence | installs the canonical licence, `--verify`, `--restore` |
| `scripts/wsl-cc-licence-assets.sh` | after regenerating a licence | recreates `/opt/synopsys/license/assets` + manifest |
| `scripts/wsl-cc-display-fix.sh` | if `custom_shell` differs | applies/verifies the HAL correction, keeps the original |
| `scripts/wsl-customcompiler-feature-audit.sh` | licence investigation | feature presence across all licences + what the daemon serves |
| `scripts/wsl-customcompiler-lic-probe.sh` | licence investigation | bounded probe returning the FlexNet error and exit code |
| `scripts/wsl-customcompiler-stage.sh` | media staging | copies media to ext4 and verifies `cksum` |
| `scripts/wsl-customcompiler-install.sh` | single-product install | batch install of Custom Compiler only |
| `scripts/wsl-synopsys-install.sh` | Fusion install | batch install of Fusion Compiler |
| `scripts/wsl-synopsys-deps.sh` | new host | installs the runtime dependency set + `vm.max_map_count` |
| `scripts/wsl-synopsys-patch-tree.sh` | Fusion tree patching | media patchers with revert log |
| `scripts/wsl-scl-install.sh` | licensing setup | installs SCL 2025.03 and its patched daemon |
| `scripts/wsl-hostid.sh` | licence diagnosis | prints candidate hostids and the MAC actually bound |
| `scripts/wsl-eda-prep.sh` | new host | baseline host prep (dirs, ownership, limits) |
| `scripts/verify-ledger.sh` | before every commit | md5 of every ledger file, sysctl/unit invariants; exits 1 on drift |
| `scripts/x11-window-resize.sh` | one-shot resize | resizes the X window so the app re-lays out |
| `scripts/x11-window-sync.sh` | resize debugging | keeps the Windows frame and X client in step |

Run everything as `eda` from the guest:

```bash
wsl -d RHEL8 -u eda -- bash /mnt/e/Personal/WSL-EDA-Setup/scripts/<script>.sh
```

---

## 7. Verification gates (what "working" means)

| Gate | Command | Expected |
|---|---|---|
| Licence service | `wsl-scl-license-server.sh status` | `snpslmd: UP` |
| Fusion checkout | `wsl-scl-smoke-test.sh` | `RESULT: smoke test PASSED (exit 0)` |
| Custom Compiler starts | `custom_compiler -help` | `rc=0`, version banner |
| Licence checkout + GUI | `custom_compiler -gui true -batch true -command 'puts CC_SMOKE_OK'` | `rc=0`, `CC_SMOKE_OK` in log, no `FlexNet`/`LICENSE-010` |
| Home window | `ccstart` | prints `Custom Compiler home window is ready.` |
| Ledger | `verify-ledger.sh` | `RESULT ledger matches (…)` |
| Full stack | `cc-full-stack-test.sh` | `RESULT: FULL STACK PASSED` |

Screenshots are deliberately **not** committed (they date quickly and are large); capture your own
after a successful launch if you need evidence, and record the command and exit code instead.

---

## 8. PDK layer

Public PDKs are staged under `/home/eda/pdks` and wired into Custom Compiler through library
definition files and layer-display resources:

| File | Role |
|---|---|
| `pdk_lib.defs` | default startup set: `INCLUDE /home/eda/lib.defs` + GT2N, ASAP7, FreePDK45 and the `cc-open-pdk` cell libraries |
| `pdk_profiles/<tech>.lib.defs` | one technology only — `gt2n`, `asap7`, `freepdk45`, `sky130a`, `gf180mcud`, `ihp-sg13g2`, `icsprout55` |
| `lib.defs` | vendor sample include (`INCLUDE $SYNOPSYS_CUSTOM_INSTALL/samples/lib.defs`); `$SYNOPSYS_CUSTOM_INSTALL` is set by the tool wrapper to `<root>/auxx` |
| `display/<tech>/` | palettes: `.drf` (ASAP7, FreePDK45), `.lyp` (SKY130, GF180, IHP), `.tcl` (GT2N) |
| `scripts/cc-pdk-display.tcl` | loaded by the launcher via `-tcl`; loads the palette with `dr::loadDisplayResources` or `source` |
| `scripts/cc-import-pdk-abstracts.sh` | imports the abstract cell libraries |

**Runtime location (ext4, not the repo).** Custom Compiler is started with `-libDefFile` and `-tcl`,
so those files must not be read over 9p. `scripts/wsl-install-runtime.sh` installs the runtime set:

```
/home/eda/cc-config/lib.defs, pdk_lib.defs, cc-pdk-display.tcl, pdk_profiles/*
/home/eda/bin/cc-start.sh, fc-start.sh, wsl-cc-display-fix.sh, wsl-scl-license-server.sh
```

The `ccstart`/`fcstart`/`fclic` aliases execute from `/home/eda/bin`; `cc-start.sh` resolves its config
from `$HOME/cc-config` and falls back to the repository only for development. The repository stays the
source of truth — edit here, then re-run the installer. All copied files are recorded in host ledger §9.1.

```bash
bash scripts/cc-start.sh -tech gt2n      # GT2N only, with its layer palette
bash scripts/cc-start.sh                 # all registered libraries
```

Caveat: only GT2N, ASAP7 and FreePDK45 ship a Custom Compiler display resource; the other four
launch with the default palette and say so on stderr. Details and per-kit verification are in the
CC runbook ("Public PDK staging and Custom Compiler integration").

---

## 9. Known limitations

- **Licence tiers.** The Licence menu offers Frontend/Basic/Router (backed by
  `SynopsysCustomSchematic` / `SynopsysCustomLayout` / `SynopsysCustomRouterAuto`). Backend, Elite and
  Apex have no backing feature in the served licence, so commands gated on them refuse. Nothing in
  this repository changes that.
- **PrimeWave** is installed and on `PATH`; launching it standalone is unverified.
- **Headless batch** (`-gui false`) uses the bundled Xvfb, which fails on this host; use the WSLg
  path (`-gui true -batch true`).
- **WSL resize/repaint.** Resizing the Windows frame corrupts the Fusion window; resize the X window
  instead (`x11-window-resize.sh`). Launch at the size you want.
- **WSL2 is not a vendor-supported platform.** Warnings are recorded per tool rather than waived.
- **Disk.** The WSL virtual disk only grows; after large deletions the host file keeps its
  high-water mark until it is compacted (export/import is the reliable method here — sparse
  conversion did not reclaim existing blocks).

---

## 10. Repository workflow

```bash
git status                 # what changed
bash scripts/verify-ledger.sh          # gate: host must match the ledger
git add -A && git commit -m "…"        # commit the change *and* its doc/ledger update
git tag stable-N                        # optional rollback point before risky work
```

Rollback is local-only history:

```bash
git restore <file>            # undo uncommitted edit
git reset --hard <sha>        # return to an earlier commit
git reflog                    # recover a commit you moved away from
```

The first commit is the baseline; anything deleted before it (staged vendor media, test trees,
large logs) is not recoverable from git. Vendor media can always be re-staged from `D:` with the
scripts in §6.
