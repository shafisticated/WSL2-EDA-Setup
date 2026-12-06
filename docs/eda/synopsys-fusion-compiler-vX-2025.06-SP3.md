---
doc: tool
vendor: Synopsys
tool: Fusion Compiler
version: X-2025.06-SP3
platform: RHEL 8.10 (WSL2)
status: verified
last-verified: 2026-12-06
---

# Synopsys Fusion Compiler vX-2025.06-SP3 — Setup

> Split from the Custom Compiler document: Synopsys
> Custom Compiler and Synopsys Fusion Compiler are tracked as separate tools.

Host-wide facts (RAM, hostid, limits, GUI) live in
[00-host-wsl-rhel8.md](00-host-wsl-rhel8.md). This document covers only Fusion Compiler.

---

## 1. Platform support

| Requirement | Source | Host |
|---|---|---|
| RHEL 8.4+ (X-Foundation 2025.06/2025.09/2025.12) | Supported Platforms, X-Foundation page | RHEL 8.10 ✅ |
| `setup-2.12.2-2.el8`+ (fixes `.cshrc` over ssh) | same page | `setup-2.12.2-9.el8` ✅ |
| AVX2 CPU | same page (minimum hardware) | present ✅ |
| ext3/ext4 install target | SCL page | ext4 ✅ |
| 65535+ file descriptors | SCL page | 65536 ✅ |
| Installer 5.7 minimum, 5.9 recommended | Installer README 5.9 | **installed** — 5.9.0 via batch run; install completed |
| Install as non-root user | Installer README 5.9 | `eda` owns `/opt/synopsys` ✅ |

---

## 2. Gaps and state

| Item | State | Notes |
|---|---|---|
| Motif | installed | `motif-2.3.4-24.el8_10` |
| X11 client libs | installed | shared baseline |
| Mesa GL/GLU | installed | shared baseline |
| `ksh`, `tcsh` | installed | vendor scripts |
| `libnsl`, `libnsl2` | installed | shared baseline |
| `lsb_release` | installed | shared baseline |
| X11 + DejaVu fonts | installed | shared baseline |
| `nofile` 65536 | installed | host doc §8 |
| Installer 5.9 | **installed** | 5.9.0 via batch run; `SynopsysInstaller_v5.9.run` md5 `5fe916d37eecc7d86f1faab7e51c6106` / sha256 `74569850d4fc48eb649e3ccf7de6d8178c8feebf37e551b261c15123617cb44a` verified |
| Product files | **installed** | EFT parts joined into ESTs; installed to `/opt/synopsys/tools/fusioncompiler/X-2025.06-SP3` |
| `alsa-lib` | installed | `alsa-lib-1.2.10-2.el8` — provides `libasound.so.2`, required by `lm_shell_exec`, `dgcom_exec`, `icc2_lm_exec` |
| `graphite2` | installed | `graphite2-1.3.10-10.el8` — provides `libgraphite2.so.3`, required by the same executables |
| License | **working** | checkout verified 2026-12-06 against SCL 2025.03 on port 28000 — see §5.3 and [synopsys-scl-2025.03.md](synopsys-scl-2025.03.md) |

### 2.1 Dependency check — Fusion Compiler vX-2025.06-SP3 (Synopsys Installer 5.9, batch run)

**Checked 2026-12-05** through the vendor installer prerequisite scan:

```bash
/tmp/synop-installer-probe/batch_installer -allprods \
  -source '/home/eda/media/Synopsys_Fusion_Compiler_vX-2025.06_SP3/Synopsys Fusion Compiler vX-2025.06 SP3' \
  -target /opt/synopsys/tools -platform linux64
```

Observed output (second run; first run used `-platform Linux64`):

```
		Synopsys (R) Installer
		    Version 5.9.0
...
Platforms:   linux64 common
Disk Space: 27963 MB
Target Dir: /opt/synopsys/tools/fusioncompiler/X-2025.06-SP3
...
INFO: Accept Licensed Product Agreement at 12/05/2026 07:06:34 PM
INFO: Prepare for installing X-2025.06-SP3 release of product fusioncompiler ...
INFO: Extracting linux64 package from fusioncompiler_vX-2025.06-SP3_linux64.spf ...
INFO: Extracting common package from fusioncompiler_vX-2025.06-SP3_common.spf ...
INFO: Verify SHA256 sum for fusioncompiler.bz2 ....
INFO: Verify SHA256 sum for linux64/fusioncompiler.bz2 ....
INFO: Installing X-2025.06-SP3 release of product fusioncompiler to /opt/synopsys/tools/fusioncompiler/X-2025.06-SP3 ....
INFO: Installing common package for X-2025.06-SP3 release of product fusioncompiler ...
INFO: Installing linux64 package for X-2025.06-SP3 release of product fusioncompiler ...
INFO: Running post-installation script: /opt/synopsys/tools/fusioncompiler/X-2025.06-SP3/admin/install/FC/bin/install_fc -r /opt/synopsys/tools/fusioncompiler/X-2025.06-SP3 -plat "linux64" 

Installing Fusion Compiler ...

INFO: Installation for X-2025.06-SP3 release of product fusioncompiler has finished successfully.

INFO: See installer log file /tmp/synop-installer-probe/installer.log

For any post-installation setup requirements, see the product-specific
chapters in the Installation Guide at https://www.synopsys.com/install
...
Installation finish at: 12/05/2026 07:11:17 PM
```

Dependency/prerequisite outcome:

- **First run** (`-platform Linux64`): `ERROR: Installation of X-2025.06-SP3 release of prod fusioncompiler cannot continue: Missing platform dependent packages` — the `Linux64` token was rejected; no install performed.
- **Retry** (`-platform linux64`): prerequisite phase passed, ESTs joined, SHA256 verified, install + post-install script completed → **success**.

Result: the Fusion Compiler vX-2025.06-SP3 dependency set is satisfied on this host for the `linux64` platform; the earlier media blocker for the install step is cleared (license activation still pending).

---

## 3. Install flow
### 3.1 Runtime dependencies (Synopsys Fusion Compiler vX-2025.06-SP3)

Install the documented runtime dependency set (Motif/X11/Mesa/shells/fonts/lsb) — idempotent
script; also sets `vm.max_map_count = 262144` if `/etc/sysctl.d/99-eda.conf` is absent:

```bash
wsl -d RHEL8 -u root -- bash scripts/wsl-synopsys-deps.sh
```

### 3.2 Stage media on ext4

```bash
mkdir -p /home/eda/media
cp -r /mnt/d/Downloads/Synopsys_Fusion_Compiler_vX-2025.06_SP3 /home/eda/media/
```

### 3.3 Verify installer + product checksums

- Installer `SynopsysInstaller_v5.9.run`: md5 `5fe916d37eecc7d86f1faab7e51c6106`, sha256
  `74569850d4fc48eb649e3ccf7de6d8178c8feebf37e551b261c15123617cb44a` — both match
  `installer_INSTALL_README.txt`.
- EFT product parts (`fusioncompiler_vX-2025.06-SP3_common.spf.part00..03`, `..._linux64.spf.part00..01`):
  md5s match `checksum_info.txt`.

### 3.4 Run vendor installer (batch)

```bash
/tmp/synop-installer-probe/batch_installer -allprods \
  -source '/home/eda/media/Synopsys_Fusion_Compiler_vX-2025.06_SP3/Synopsys Fusion Compiler vX-2025.06 SP3' \
  -target /opt/synopsys/tools -platform linux64
```

Automated variant (same steps, via script):

```bash
wsl -d RHEL8 -u eda -- bash scripts/wsl-synopsys-install.sh
```

Installer notes:

- `batch_installer` = batch mode; `-allprods` installs all products from source; `-source`/`-target` set locations; `-platform` selects platform token (lowercase, e.g. `linux64`).
- Target must be the **parent** directory, not the product/version directory.
- Run as `eda`; root installs need `-install_as_root` and are discouraged.

### 3.5 Post-install

- Install tree created: `/opt/synopsys/tools/fusioncompiler/X-2025.06-SP3`.
- Post-install script ran: `install_fc -r /opt/synopsys/tools/fusioncompiler/X-2025.06-SP3 -plat "linux64"` → `Installing Fusion Compiler ... finished successfully`.

---

## 4. Launching the interactive GUI

Run `fcstart` in an interactive RHEL8 shell as `eda`. From PowerShell, run:

```powershell
wsl -d RHEL8 -u eda -- bash /mnt/e/Personal/WSL-EDA-Setup/scripts/fc-start.sh
```

The launcher checks the local licence service and whether a Fusion instance is
already running. For a new session it changes to the user's home directory,
opens an initially minimized xterm titled **Fusion Compiler console**, and runs
the native GUI in that terminal. Keep the console open for the session.
The launcher waits for the Fusion window title. A window title alone does
not verify input. The File-menu check in §5.4 verifies it.

Shell aliases (added to `/home/eda/.bashrc`, recorded in the host ledger §9.1):

```bash
alias fcstart='bash /mnt/e/Personal/WSL-EDA-Setup/scripts/fc-start.sh'
alias fclic='bash /mnt/e/Personal/WSL-EDA-Setup/scripts/wsl-scl-license-server.sh status'
```

The vendor home page is a website and needs a browser on the Windows side, e.g.
`powershell.exe -NoProfile -Command "Start-Process 'https://www.synopsys.com/implementation-and-signoff/physical-implementation/fusion-compiler.html'"`;
the locally installed documentation index is
`/opt/synopsys/tools/fusioncompiler/X-2025.06-SP3/doc/ICC2/olh/index.html`.

---

## 5. Verification

- [x] `installer` completes without prerequisite errors (2026-12-05: batch run finished successfully; see §2.1)
- [x] binaries load and report their version (`lm_shell -version`, `fc_shell -version`) — 2026-12-05, see §5.1
- [x] batch shell starts with a checked-out licence and executes Tcl — 2026-12-06, see §5.3
- [x] GUI launches under WSLg and responds to mouse clicks (2026-12-06, §5.4).
- [x] license checkout succeeds (`lmstat -a -c $SNPSLMD_LICENSE_FILE`) — 2026-12-06
- [ ] a trivial design compiles/runs (no library/tech setup yet)

Expected vs observed:

| Check | Expected | Observed |
|---|---|---|
| installer prereq scan | no blocking gaps | **passed** (2026-12-05; `-platform Linux64` → missing platform dependent packages, retry `-platform linux64` → success, install finished) |
| version smoke test | version banner, exit 0 | **passed** (2026-12-05; see §5.1) |
| license | checkout OK | **passed** (2026-12-06; see §5.3) — earlier failures recorded in §5.2 |
| GUI launch and mouse input | File opens and dismisses on click | **passed** with the native GUI and interactive console, confirmed by the user (§5.4) |

### 5.1 Smoke test (license-free)

The shells start and report their version without a license; this exercises binary loading and
the bundled runtime libraries.

```bash
D=/opt/synopsys/tools/fusioncompiler/X-2025.06-SP3
$D/bin/lm_shell -version
su - eda -c "$D/bin/fc_shell -version"
```

Observed 2026-12-05:

```
lm_shell version X-2025.06-SP3
build date: Feb 27, 2026
```

```
CUDA memory test done for device 0; used mem = 858980352
fc_shell version X-2025.06-SP3
build date: Feb 27, 2026
```

Both exit `0`. Earlier attempts failed at library load with
`error while loading shared libraries: libasound.so.2` and then
`libgraphite2.so.3: cannot open shared object file`; installing `alsa-lib` and `graphite2`
resolved them. A full functional run needs a license (not available on this host).

Shared-library check after those installs (2026-12-06):

```bash
D=/opt/synopsys/tools/fusioncompiler/X-2025.06-SP3
ldd $D/linux64/nwtn/bin/lm_shell_exec | grep 'not found'
ldd $D/linux64/nwtn/bin/fc_shell_exec | grep 'not found'
```

Both return no `not found` entries (exit 1 from `grep`, i.e. nothing matched). `fc_shell`
with no license completes its CUDA memory check and then exits `1`:
`Unable to get shell start-up license keys. Cannot invoke shell. Following license(s) must exist : Fusion-Compiler-NX.`

### 5.2 License attempt (2026-12-06)

SCL is installed (see [synopsys-scl-2025.03.md](synopsys-scl-2025.03.md)) and a license file
was generated on this host for hostid `b42e99a148fe`, port 30000, expiry `12-dec-2030`.
Two variants were tested, both with the client pointed straight at the file (no server):

```bash
D=/opt/synopsys/tools/fusioncompiler/X-2025.06-SP3
printf 'exit\n' > /tmp/fc_probe.tcl
FLEXLM_DIAGNOSTICS=3 SNPSLMD_LICENSE_FILE=/opt/synopsys/license/synopsys.dat \
  $D/bin/fc_shell -f /tmp/fc_probe.tcl
```

Variant A — line `DAEMON` + dummy `SIGN=` on every feature (kit `fix.bat` output):

```text
FlexNet Licensing checkout error: Invalid (inconsistent) license key.
 The license key and data for the feature do not match.
 This usually happens when a license file has been altered.
Feature:       Fusion-Compiler-NX
FlexNet Licensing error:-8,523
[SCL] PID:158 Client:eda:sinner:[NA] Authorization failed Fusion-Compiler-NX 2025.06
Unable to get shell start-up license keys. Cannot invoke shell. Following license(s) must exist : Fusion-Compiler-NX.
```

Variant B — the keygen output before `fix.bat` (no `SIGN=` at all):

```text
FlexNet Licensing checkout error: SIGN= keyword required but missing from the license certificate.
Missing:       SIGN1=
FlexNet Licensing error:-114,582
```

So the client insists on a genuine, self-consistent `SIGN1/SIGN2`, and rejects the dummy
value. Serving the same file from `snpslmd` fails earlier, at the file-level SSS check
(`The SSS features are garbled`, daemon exit 255).

### 5.3 Working configuration — smoke test PASSED (2026-12-06)

The licence is served by the kit's `scl2025` bundle on port **28000** (see
[synopsys-scl-2025.03.md](synopsys-scl-2025.03.md) §3). No `SNPSLMD_LICENSE_FILE` file
variant is needed any more — the client talks to the server.

```bash
bash scripts/wsl-scl-license-server.sh start     # daemon needs ~15 s to load the license
bash scripts/wsl-scl-smoke-test.sh
```

Observed:

```text
== server
    sinner: license server UP (MASTER) v11.14.1
   snpslmd: UP v11.19.7
== fc_shell
                Version X-2025.06-SP3 for linux64 - Feb 27, 2026
SMOKE: shell started
SMOKE: version = X-2025.06-SP3
SMOKE: done
RESULT: smoke test PASSED (exit 0, license checked out, Tcl executed)
```

`scripts/wsl-scl-smoke-test.sh` exits 0 only when the server reports `snpslmd: UP`, the
shell prints its version banner, all three `SMOKE:` lines appear, and no
`Unable to get shell start-up license keys` line is present.

### 5.4 Working WSLg mouse input (verified 2026-12-06)

**Symptom.** The Design Planning window rendered with the detached Tcl launcher,
but the user could not click its controls. Its first version slept for 24 hours
after `gui_start`. Its second version entered `vwait`: a Tcl/Tk button callback
ran in a standalone test, but the user reproduced the freeze in Fusion itself.

**Discovery.** This command queried the installed executable directly:

```bash
/opt/synopsys/tools/fusioncompiler/X-2025.06-SP3/bin/fc_shell -help
```

The underlying executable listed `[-gui]` as well as `[-batch]` and
`[-x command]`. The installed Tcl reference `doc/snps_gui/man/cat2/gui_start.2`
describes a separate way to start the GUI from the shell prompt.

**Exact successful launch.** With the licence service already running, these
commands ran as `eda` inside RHEL8 on the same WSLg display as the frozen
session. A second window allowed a comparison while the original stayed open.

```bash
cd /home/eda || exit 1
SNPSLMD_LICENSE_FILE=28000@localhost setsid -f xterm -iconic -T "Fusion Compiler console" -e /opt/synopsys/tools/fusioncompiler/X-2025.06-SP3/bin/fc_shell -no_log -gui </dev/null >/dev/null 2>&1
```

`setsid -f` detaches xterm from the launching shell. Xterm supplies Fusion
with an interactive terminal. `-iconic` requests a minimized console,
`-no_log` disables the Fusion command log, and `-gui` starts its native GUI.
This combination worked on the existing WSLg display. The comparison did not
isolate which individual launch setting was necessary.

**Verification.** The new window was **Fusion Compiler - BlockWindow.1 - Flat
Synthesis**, ID `0xa00009`. The original Design Planning window was `0x600009`.
The following commands ran against the new window:

```bash
xwininfo -id 0xa00009 | head -11
/tmp/xclick 55 118
xwininfo -id 0xa0001d | grep "Map State"
/tmp/xclick 55 118
xwininfo -id 0xa0001d | grep "Map State"
```

The expected result was for File to open and then close. The observed states
of its popup were `IsViewable` after the first click and `IsUnMapped` after
the second. The user independently confirmed physical mouse input worked.
Window IDs and coordinates apply only to that session. On a later launch,
click **File** twice and observe the menu appear and disappear.
No display-server change was needed. Rapid drag-resize remains a separate
check (§5.6).

**Earlier observations with the detached Tcl launcher**

Earlier observations of pointer button input:

| Observation | Evidence |
|---|---|
| Window renders, repaints, hover highlights menu items | screenshots |
| Click is delivered to the X server at the clicked coordinates | XRecord: `ButtonPress detail=1 x=95 y=133`, twice |
| No pointer grab is held by any client | `XGrabPointer` probe returns `Success` |
| The app never acts on the button press (no focus change, no menu) | menu never appears; no popup window is ever created (`xwininfo -root -tree` unchanged) |
| The same display accepts clicks/keys normally for an Xlib client | `xterm` + `Windows SendInput` → `MOUSE_PATH_OK` typed |
| Window is `WM_STATE Normal`, mapped, topmost, inside a WSLg container window | `xprop`, `xwininfo -root -tree` |

The session state is not the cause: the same failure occurs with a real design loaded
(`create_lib work` + `create_block blk1`, hierarchy shows `T blk1`) and with the empty
`BlockWindow.1` session.

Attempts that did **not** change the behaviour (all recorded so they are not repeated):

- `wsl --shutdown` to rebuild the WSLg input bridge (pointer then tracked correctly — fixed that, not the buttons)
- killing stale GUI instances (the real binary is `dgcom_exec`; `fc_shell` is only a wrapper — 8 stacked instances were found and removed)
- `QT_XCB_NO_XI2=1`, `QT_X11_NO_XI2=1`, `XLIB_SKIP_ARGB_VISUALS=1`
- disabling Xwayland's `xwayland-relative-pointer` / `-gestures` devices
- forcing the window topmost, clicking its title bar first, setting `_NET_WM_STATE_FOCUSED`
- keyboard accelerators (`Alt+F`, `Return`) via XTest
- starting a real D-Bus session bus (it was stale: socket present, no daemon)
- `QT_QPA_PLATFORM=wayland` (`gui_start` fails outright; this build is X11-only despite shipping the plugins)
- nested `Xephyr` server (app launches but paints black — no GLX)
- a VNC server (`Xvnc`, worked and was interactive, but explicitly out of scope for this host)

### 5.5 What "The active view does not have mouse tools" means

It is the status line of the **active view**, not an error, a licence problem, or an
installation problem. Mouse tools are a per-view interface: only view types that implement it
can report tools. Querying the live GUI proves it (2026-12-06):

```tcl
gui_get_window_ids            ;# -> BlockWindow.1 Layout.1 Hier.1
gui_mouse_tool -window BlockWindow.1 -list
#  FAIL: View 'BlockWindow.1' does not support mouse tool interface.
gui_mouse_tool -window Hier.1 -list
#  FAIL: View 'Hier.1' does not support mouse tool interface.
gui_mouse_tool -window Layout.1 -list
#  OK: SELECT PAN_TOOL ZOOM_IN_TOOL ZOOM_OUT_TOOL QUERY_TOOL ... (61 tools)
gui_mouse_tool -window Layout.1 -current
#  SELECT
```

| View | Mouse-tool interface | Note |
|---|---|---|
| `BlockWindow.1` | no | the design/block window itself |
| `Hier.1` | no | hierarchy browser view |
| `Layout.1` (`gui_create_window -type Layout -parent BlockWindow.1`) | **yes** | 61 tools, `SELECT` active by default |

The message therefore appears whenever the active view is the block window or the hierarchy
browser — the default arrangement when the GUI starts. Closing `Hier.1`
(`gui_close_window -window Hier.1`) leaves the block window active and the message stays.

View types come from the tool: `gui_get_window_types -type child` lists
`Layout Schematic Symbol BlockDiagram Console Hier ...`; `-type toplevel` lists
`TopLevel AcgWindow BlockWindow CTSWindow TimingWindow UserTableWindow ...`.

Practical consequence: to use mouse tools (SELECT, ZOOM_IN_TOOL, rulers, routing tools) a
**Layout or Schematic view must be the active view**; the message tells you it is not. Creating
the design gives the window its real title (`... - work:blk1.design [write]`) but does not by
itself activate a tool-capable view.

This is independent of the input failure in §5.4: the same click test fails with `Layout.1`
created, the design open, and `SELECT` reported as the current tool.

### 5.6 Window rendering and resize (WSLg compositor defect)

The GUI renders correctly the moment it is launched, and keeps rendering correctly if left
alone. What breaks it is resizing / window management:

| Action | Result |
|---|---|
| launch, untouched | full UI renders correctly — menus, tool palette, Hierarchy, `Layout` view tab, View Settings, Console/Script Editor ([img/fusion-compiler-gui.png](img/fusion-compiler-gui.png)) |
| one programmatic resize (`MoveWindow` 1300×860 → 1400×900) | still renders correctly |
| simulated interactive drag: 24 rapid resizes in ~2 s | content disappears/degrades; the window shows vertical stripe garbage (other windows' pixels sampled with the wrong stride); the window also does not stay where it is placed |

Notably the **application does not crash** in the drag case: `dgcom_exec` keeps running and its
X window is still present with the design open (`work:blk1.design [write]`). Only the
Windows-side window/rendering layer is broken.

Mechanism (measured): WSLg resizes its **outer frame** but never resizes the X window inside
it. Frame `1349x880` vs client `1273x783` — the uncovered 76×97 px band is drawn as garbage,
and because the app never receives the size change it never re-lays out or repaints. That is
exactly the "it just renders the initial snapshot" symptom.

### Fix — keep the client matched to the frame

`scripts/x11-window-sync.sh` polls the frame geometry and issues `XResizeWindow` on the app
window whenever the two diverge, so the app re-lays out and repaints:

```bash
DISPLAY=:0 nohup bash scripts/x11-window-sync.sh "Fusion Compiler" > /tmp/fc_sync.log 2>&1 &
```

Verified 2026-12-06: with the watcher running the client is kept equal to the frame
(frame `1476x947` → client `1400x850`), and one drag-resize sequence then rendered cleanly.
**However this is not a reliable fix**: in later runs the same watcher left large unpainted /
striped regions (the client was resized correctly but the application did not repaint the newly
exposed area, even with `XClearArea(exposures=True)` forced). Treat it as a partial mitigation,
not a solution — the only clean state observed is **launch at the size you want and do not
resize**.

One-shot alternative for a specific size:

```bash
DISPLAY=:0 bash scripts/x11-window-resize.sh 1600 900 "Fusion Compiler"
```

These resize observations were made with earlier launchers. Repeat the drag-resize test with the native GUI before applying the watcher.

### 5.7 Launch anti-patterns (do not repeat)

A working GUI was once debugged for hours as if it were broken because of how it was started.
Every item below was actually done and actually cost that time. Facts are in §4/§5.4.

| Anti-pattern | What it produced | Do this instead |
|---|---|---|
| Guessing the GUI flag instead of reading `-help` | concluded "this media ships no GUI binary" — false; `bin/fc_shell -help` lists `[-gui]` | run `fc_shell -help` and read `doc/snps_gui/man/cat2/*` **first** |
| `fc_shell -f script.tcl` under `nohup/setsid < /dev/null` | window rendered, every click ignored (no TTY for the GUI) | `setsid -f xterm -iconic -T "Fusion Compiler console" -e $D/bin/fc_shell -no_log -gui` |
| holding the session with `after 14400000` / `vwait` | freeze; `vwait ::fc_session_timeout` in the GUI log | let the native `-gui` session own its own loop |
| launching again without checking | 8 stacked `dgcom_exec` processes; stale windows swallowed clicks | check `pgrep -f dgcom_exec` first; one instance only |
| `pkill -f fc_shell` to "restart" | only the wrapper dies; the GUI and its windows survive | kill/verify `dgcom_exec`, then confirm zero windows via `xwininfo -root -tree` |
| blaming WSLg input before the launch method was proven | XRecord/XTest/XInput2/Xephyr/VNC detour, all inconclusive | prove one working launch + one working click first (§5.4) |
| resizing the Windows frame | stripe garbage / "stale snapshot" | resize the X window (`scripts/x11-window-resize.sh`) |
| reporting "it works" from one screenshot | two retractions | use a check that exits 0/1 and paste its output |
| ignoring a stale session bus | GUI window appears then closes at ~18 s | ensure a live `dbus-daemon --session` before launching (§5.4, AGENTS.md rule 6) |

The launcher `scripts/fc-start.sh` now enforces the instance check, the licence prerequisite and
the terminal-based launch, so the working recipe is the default path.

---

## 6. License kit applied to this tree

The kit's binary patchers were run over the whole install tree (as its readme instructs for a
`syn_vP-...` directory), with the tool's own revert log kept on disk:

```bash
cd /opt/synopsys/tools/fusioncompiler/X-2025.06-SP3
/home/eda/media/.../crack/crack/pubkey1.6/pubkey_verify -y
/home/eda/media/.../crack/crack/pubkey1.6/synopsys_checksum -y
```

Observed 2026-12-06:

```text
Total search 407028 files.
Total 34 file are changed.
...
Total search 407029 files.
Total 1 file are changed.
```

`patch_log.txt` (36 lines, md5 `fd4cbc224371acd4181cdce5924c386f`) records each patched file
with its address and the original bytes, e.g.:

```text
./rtl_restruct_gensys/SPYGLASS_HOME/lib/libNPI.so:04667210:41 57 49
./rtl_restruct_gensys/SPYGLASS_HOME/auxi/tkgui-new/Linux4/ispy_lic.so:00AD83A0:41 57 49
```

Revert (removes every change made by `pubkey_verify`):

```bash
cd /opt/synopsys/tools/fusioncompiler/X-2025.06-SP3
/home/eda/media/.../crack/crack/pubkey1.6/pubkey_verify -r
```

The checkout failure in §5.2 was reproduced with this patch in place, so the patched files
alone do not make the generated license valid — the remaining gate is the `SIGN1/SIGN2`
verification in the FlexNet client.

---

## 7. Change log

| Date | Change |
|---|---|
| 2026-12-05 | Downloaded Fusion Compiler vX-2025.06-SP3 via Downloadly (parts 1–6); installer + EFT parts checksum-verified; staged to `/home/eda/media`; batch install via Synopsys Installer 5.9 (`-platform linux64`) → dependency check passed, install finished successfully; status → `installed` |
| 2026-12-05 | License-free smoke test: `lm_shell_exec`/`dgcom_exec`/`icc2_lm_exec` were missing `libasound.so.2` and `libgraphite2.so.3` → installed `alsa-lib-1.2.10-2.el8` and `graphite2-1.3.10-10.el8` from the RHEL repos; `lm_shell -version` and `fc_shell -version` now pass (both X-2025.06-SP3, build 2026-02-27) |
| 2026-12-06 | Licence kit staged: SCL 2025.03 + 2026.03 installed (own docs), license generated for hostid `b42e99a148fe`, `snpslmd` patched. Tool tree patched with `pubkey_verify -y` (34 files) and `synopsys_checksum -y` (1 file), revert log `patch_log.txt`. Checkout still fails: `-8,523` (dummy SIGN) / `-114,582` (missing SIGN) — see §5.2 |
| 2026-12-06 | **Smoke test PASSED.** Working licence served by the kit `scl2025` bundle (`LD_PRELOAD` shim, hostid `0242ac110002`, port 28000); `fc_shell` starts, prints `Version X-2025.06-SP3`, executes Tcl, `RESULT: smoke test PASSED`. GUI remains unverified — no GUI binary in this media (§5.4) |
| 2026-12-06 | GUI brought up with `gui_start` (it renders; screenshot in `img/`), and its input failure isolated: `ButtonPress/Release` are delivered (XRecord) but the app never acts on them, while `xterm` on the same display accepts clicks. Licence cleared as a cause (all five startup features checkout `succeeded`). Full attempt list recorded in §5.4 |
| 2026-12-06 | Status message "The active view does not have mouse tools" investigated and explained (§5.5): mouse tools are a per-view interface — `gui_mouse_tool -list` errors for `BlockWindow.1`/`Hier.1` but returns 61 tools with `SELECT` active for a created `Layout.1`. The message is informational, not a fault |
| 2026-12-06 | Window rendering/resize behaviour characterised (§5.6): renders correctly at launch and after a single resize, but 24 rapid resizes (simulated drag) destroy the window rendering — vertical stripe garbage — while `dgcom_exec` keeps running with its X window intact. Attributed to WSLg on Windows build 10.0.26220.9836 (WSLg 1.0.79); not an app/licence fault |
| 2026-12-06 | Resize workaround found and packaged: resizing the **X window** (`XResizeWindow`, `scripts/x11-window-resize.sh`) makes the app re-layout correctly at the new size, while resizing the Windows frame corrupts it. `wsl --update` and `--pre-release` both report already-latest (WSL 3.0.5.0 / WSLg 1.0.79) |
| 2026-12-06 | Added `scripts/fc-start.sh`: one command to bring up the tool's own home screen (starts the licence server if down, refuses a second instance, waits for the window). Shell aliases `fcstart` / `fclic` added to `/home/eda/.bashrc` (recorded in host doc §9.1). A short-lived `fc-home.sh` that opened the vendor *web* page was removed — not what was wanted |
| 2026-12-06 | Corrected the blocking Tcl wait in the GUI launcher. Verified Tcl callback dispatch and timer completion on RHEL8. Fusion menu input and resize remain pending a successful startup checkout (§5.4). |
| 2026-12-06 | Ran `wsl -d RHEL8 -u eda -- bash scripts/fc-start.sh`. Expected the home window. Observed `Fusion Compiler - BlockWindow.1 - Design Planning` (1273×783), launcher exit 0. The GUI log reached `vwait ::fc_session_timeout`. |
| 2026-12-06 | Verified native GUI startup and mouse input on WSLg (§5.4). Two clicks mapped and unmapped File, and the user confirmed normal input. Updated the launcher and promoted the tool to `verified`. |
