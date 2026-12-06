# Project State
- **Current Goal:** Custom Compiler V-2023.12-SP1 is licensed and launches on RHEL8 WSLg; keep the install/licence chain reproducible and finish PrimeWave + Cadence.
- **Status:** Blocked (license server rejects CustomInfrastructure checkout)

## Key Decisions & Architecture
- One document per tool and host mutation ledger remain required.
- CC uses the existing SCL service at 28000@localhost. Served licence is baseline scl2025 plus the corrected SIGN-bearing CustomInfrastructure, CustomCompiler and CustomDesigner blocks. MD5 6230d94e381fa4163e195e4ca4425e5a.
- CC startup fault was a null legacy HAL/D-Bus callback. The runtime-confirmed unavailable-result fallback is three bytes at custom_shell file offset 0x13a49610, 55 48 89 replaced with 31 c0 c3.
- Full pre-change executable backup is /home/eda/media/cc-hal-guard/custom_shell.original. Exact hashes, evidence and rollback are in the CC runbook.

## Completed Work
- Added `ccstart -tech <id>` to select one PDK and load its available Custom Compiler palette from /home/eda/display. Batch checks verified all seven library profiles and one packet each for GT2N, ASAP7, and FreePDK45. Host ledger matches 44 files.
- Runtime files moved off 9p: `/home/eda/cc-config` (lib.defs, pdk_lib.defs, cc-pdk-display.tcl, pdk_profiles) and `/home/eda/bin` (cc-start, fc-start, wsl-cc-display-fix, wsl-scl-license-server) installed by `scripts/wsl-install-runtime.sh`; aliases repointed. The product no longer reads config or Tcl from `/mnt/e`. Ledger 55 files.
- Copied the verified PDK palette collection to /home/eda/display and recorded hashes in the host ledger.
- Collected upstream PDK display resources and recorded their formats in display/README.md.
- Fixed FreePDK45 dcont PCell module lookup in ccstart. Verified a read-only PMOS layout open in batch.
- GT2N named technology saved and palette added to ccstart. Fresh batch verified named layers, a palette packet, and the NAND layout.
- Imported four additional OpenAccess standard-cell abstract libraries and verified one sample each plus shared ccstart library discovery. See Custom Compiler runbook.
- Added the Windows shortcut Custom Compiler.lnk, which runs the ccstart launcher as eda on RHEL8.
- ccstart loads the shared pdk_lib.defs. A Custom Compiler batch launch verified GT2N, ASAP7, and FreePDK45 libraries alongside the default libraries.
- Public PDKs staged under /home/eda/pdks. GT2N technology imported and NAND2 schematic opened in Custom Compiler. FreePDK45 and ASAP7 OA tech libraries resolved. ICsprout core GDS and NLDM assets verified and extracted. Ciel enabled SKY130, GF180MCU, IHP SG13G2 and FreePDK45. Details in the Custom Compiler runbook.
- Added a step-by-step Custom Compiler setup and verification walkthrough to the existing runbook.
- `scripts/wsl-cc-display-fix.sh`: the legacy-HAL display correction for `custom_shell` (offset `0x13a49610` → `31 c0 c3`), idempotent, verifies both hashes (`02175626…` → `58dd234a…`) and preserves the original. Required for the GUI: with it, `1 Home - Custom Compiler` opens and exits cleanly. Part of full-stack stage F.
- `scripts/cc-full-stack-test.sh`: A→I full-stack test (preflight → media md5/cksum → Installer 5.9 from the `.run` → text-install both products → `1patch -ecc` → licence transplant → tool/licence probe → Fusion regression). **RESULT: FULL STACK PASSED**, 33 min, log `/tmp/cc-full-stack-20261206-124305.log`. Run modes: `--preflight`, `--from <A..I>`. Documented in the tool doc §5.6.
- `docs/eda/synopsys-custom-compiler-V-2023.12-SP1.md` §5.5: end-to-end licence-checkout recipe (media verification → Installer 5.9 from the `.run` → text installer → `1patch -ecc` → keygen with three features added to `Synopsys.src` → `fix.bat` → signed-block transplant into `scl2025.dat`), with a failure map and artefact table. Automated as `scripts/wsl-cc-licence-apply.sh` (`--verify` / `--restore`, tested 2870 → 2873 → 2870).
- `scripts/cc-start.sh`: Repeatable native GUI launch through xterm, local service/feature check, single-instance check, PrimeWave PATH, and home-window detection.
- `docs/eda/synopsys-custom-compiler-V-2023.12-SP1.md`: Verified GUI and File menu, CustomInfrastructure and SynopsysCustomLayout checkout, console CC_DISPLAY_READY, and batch CC_SMOKE_OK with exit 0. Status verified.
- `docs/eda/00-host-wsl-rhel8.md`: Licence, backed-up executable change, strace/gdb package transactions, and generated runtime objects recorded. Ledger matches 22 files.
- Custom Compiler GUI evidence: `CC_DISPLAY_READY` on the console, home window `1 Home - Custom Compiler`, and batch `CC_SMOKE_OK` with exit 0. Screenshots are not committed (see §7 of README.md).
- Fusion Compiler retains its previously verified GUI and batch setup.
- PrimeWave V-2023.12-SP1 is installed as companion, with its own document.

## Active Issues / Blockers
- ~~Custom Compiler launches fail with FlexNet `-53,147`~~ **fixed 2026-12-06.** Cause: `snpslmd`
  validates the licence-file fingerprint **once, at daemon start**; the working licence is stock +
  three appended blocks, so its fingerprint no longer matches. A daemon started directly on that file
  logs `INVALID license file fingerprint` and then rejects every checkout with
  `-53,147` ("vendor-defined checkout filter") while `lmstat` still lists all 2873 features — which
  is why the tool reported a client-side `LICENSE-010`. It appeared after a `wsl --shutdown` because
  the restart skipped the earlier `lmreread` path.
  **Prevention (in code):** `wsl-scl-license-server.sh start` now starts on the stock licence, swaps
  in `scl2025-with-cc.dat`, runs `lmreread`, and finishes with a real `lmdiag` checkout probe (exits
  1 if the licence is listed but not grantable). `cc-start.sh` and `cc-postinstall-stack.sh` (stage G)
  probe the same way and restart the service through that order before giving up. Verified by
  reproducing the broken state: direct start → checkout REJECTED → `ccstart` repaired it → granted.
- Design/PDK/simulation workflows are untested. PrimeWave standalone launch is unverified.
- CC plain headless mode uses the bundled Xvfb and remains unverified. Tested batch mode uses WSLg.
- Cadence Virtuoso installation media is still missing.
- WSL2 is outside vendor-supported platform coverage.

## Next Steps
1. Use the running Custom Compiler GUI, or launch from PowerShell with `wsl -d RHEL8 -u eda -- bash /mnt/e/Personal/WSL-EDA-Setup/scripts/cc-start.sh`.
2. When requested, configure a PDK and verify a real design workflow.
3. After any `wsl --shutdown`, start the licence service through `wsl-scl-license-server.sh start` (or simply `ccstart`) — never by launching `lmgrd` directly on the edited licence.
