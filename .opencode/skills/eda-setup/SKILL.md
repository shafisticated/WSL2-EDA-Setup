---
name: EDA Setup
description: Use when installing, configuring, upgrading, verifying, troubleshooting, or documenting any EDA tool on this WSL2 RHEL 8 host — Synopsys, Cadence, Siemens EDA, Ansys, Keysight, Silvaco, Empyrean — including the mandatory one-document-per-tool documentation contract.
---

# EDA Setup

Set up and document EDA tools on the shared WSL2 RHEL 8.10 host. Covers vendor
requirements, host prep, installers, licensing, GUI, verification, and the docs.

## Non-negotiable documentation contract

Do this **every time**, in the same turn as the change:

1. Create or update `docs/eda/<vendor>-<tool>-<version>.md` for the tool. One tool per file.
2. Update `last-verified` and append a change-log row.
2a. **Record every system mutation, before the turn ends.** Any file written/modified/deleted,
   package transaction, service enable/disable/remove, sysctl, limit, or network/`wslconfig`
   change goes into the host doc §9 ledger with the exact content and an `md5sum`. If it is
   not in the ledger, it did not happen: undo it or document it before doing anything else.
2b. **Check for drift on revisit.** Re-run the ledger's `md5sum`s. A mismatch means either the
   ledger is stale (intended change → update it) or the host drifted (unintended → restore).
   The documented state and the real state must never disagree.
3. Update the status table in `docs/eda/README.md` if the doc is new or its status changed.
4. Put host-wide facts in `docs/eda/00-host-wsl-rhel8.md` only; tool docs link, never duplicate.
5. Record commands verbatim with expected vs observed output.
6. Cite a vendor source per requirement, or mark it `inferred`.
7. Never leave a tool's setup only in the chat transcript.
8. Update `PROGRESS.md` (project root) whenever a sub-task completes, a decision is made, or a blocker appears — it is the cross-session memory. Read it first at session start.

Status vocabulary: `planned` → `prepared` → `installed` → `verified` → `broken`.

## Workflow

### 0. Read before touching anything

- `docs/eda/README.md` — index, flow, shared pitfalls
- `docs/eda/00-host-wsl-rhel8.md` — what the host already guarantees
- the tool's own doc if it exists

### 1. Establish vendor requirements

| Vendor | Where |
|---|---|
| Synopsys | `synopsys.com/support/.../supported-x-foundation.html`; installer README at `synopsys.com/content/dam/synopsys/support/documents/installation/readme/`; product `<name>_INSTALL_README.txt` in EFT dir |
| Cadence | media `README.txt`; `checkSysConf`; Cadence platform matrix PDF; Cadence Community forum posts by staff |
| Siemens EDA | SupportCenter (login), media `README` |

Most per-product package lists are login-gated. Say so; do not invent a list and present it
as official. Build a superset, label it `inferred`, and let the vendor validator correct it.

### 2. Probe the host (read-only)

```bash
rpm -q <pkg>                       # installed?
dnf -q list --available <pkg>      # available?
sysctl -n vm.max_map_count
ulimit -Sn; ulimit -Ss
hostname -f; getent hosts "$(hostname)"
df -T /
ls -l /bin/csh /bin/ksh
```

### 3. Stage media on ext4

Never install from or into `/mnt/d` — 9p is slow and breaks locking/permissions.
Copy to `/home/<user>/media` or `/opt`.

### 4. Run the vendor validator first

| Vendor | Command |
|---|---|
| Synopsys | installer prerequisite scan; `$SYNOPSYS/installer/bin/...` |
| Cadence | `<inst>/tools/bin/checkSysConf <product>` |
| Siemens | vendor `checkSysConf` equivalent |

Its output is the authoritative gap list. Fix that, not your assumptions.

### 5. Apply changes

Packages with `dnf`, kernel knobs in `/etc/sysctl.d/99-eda.conf`, limits in
`/etc/security/limits.d/` **plus** `/etc/profile.d/` (WSL shells skip PAM, so `limits.conf`
alone does not apply).

### 6. Install as non-root

Run installers as the normal user (`eda`), target on ext4, parent directory as target.
Root only for one-time bootstraps (`SETUP.SH`, InstallScape).

### 7. License

| Model | Mechanism |
|---|---|
| Node-locked | FlexLM hostid = MAC. In `networkingMode=mirrored` the guest inherits permanent adapter MACs; on this host the Ethernet MAC is `B4-2E-99-A1-48-FE`. Never pin a MAC with `ip link` — Hyper-V drops spoofed MACs and networking dies. Bind by MAC value, not interface name. |
| Served | `port@host`; mirrored networking handles outbound fine (NAT also works) |
| Local daemon | needs Windows firewall/portproxy for inbound |

### 8. Verify, then document

Paste real output: GUI launch, license checkout, one batch run. "It works" is not a result.
Then complete the doc contract above.

## Shared failure table

| Symptom | Cause | Fix |
|---|---|---|
| `libnsl.so.1: cannot open` | RHEL 8 ships `libnsl2` | `dnf install libnsl` |
| MAC-bound license dies after restart in NAT mode | WSL can assign a new guest MAC | Use mirrored networking and bind to the physical adapter MAC. See the host runbook. |
| Blank window / `BadMatch` | WSLg + Motif | `XLIB_SKIP_ARGB_VISUALS=1` |
| GL crash in layout | WSLg GL path | `LIBGL_ALWAYS_SOFTWARE=1` |
| "unsupported OS configuration" | new kernel vs vendor whitelist | vendor bypass (`W3264_NO_HOST_CHECK=1` for Virtuoso) |
| mmap/allocation failures | `vm.max_map_count` 65530 | raise to 262144 |
| `Too many open files` | fd limit | 65536 soft |
| Slow install / broken locking | installing on `/mnt/d` | move to ext4 |
| Vendor refuses support | WSL2 unsupported | document, keep VM/bare-metal fallback |

## Definition of done

- [ ] Vendor validator reports no gaps (or every remaining gap is documented with a reason)
- [ ] Tool launches GUI and completes one batch run
- [ ] License checkout verified
- [ ] Tool doc: requirements table, gaps, commands, env, verification output, known issues, change log
- [ ] Host doc §9 ledger updated with every file, package transaction, service, sysctl and limit touched; `md5sum` re-checked
- [ ] `docs/eda/README.md` status table updated
- [ ] Status set honestly (`verified` only after real output is pasted)
