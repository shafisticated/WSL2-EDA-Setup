---
doc: methodology
scope: licensing
vendor: vendor-neutral (FLEXlm / FlexNet, Synopsys SCL)
status: active
last-verified: 2026-12-06
---

# License diagnostics — the efficient order of operations

**Scope:** given a licence service and a tool that refuses to start, determine *which layer* is
failing before changing anything. Diagnostics and configuration only; this document does not
cover making an invalid or expired licence valid.

Derived from the 2026-12-06 Synopsys session, where hours were spent on the wrong layer
(the launch method) because the failure was never localised (see
[synopsys-fusion-compiler-vX-2025.06-SP3.md](synopsys-fusion-compiler-vX-2025.06-SP3.md) §5.7).

---

## 1. Layer model

A checkout traverses six layers. Each one fails differently, and the error text names the layer
if you read it.

| # | Layer | Question |
|---|---|---|
| 1 | Client configuration | Is the env var set (`SNPSLMD_LICENSE_FILE` / `LM_LICENSE_FILE`, `port@host` vs file path)? |
| 2 | Transport | Does the port accept a connection? Does the hostname resolve? |
| 3 | Server manager (`lmgrd`) | Is it up, and did it accept the `SERVER` line? |
| 4 | Vendor daemon (`snpslmd` / `cdslmd`) | Did it start and stay up? |
| 5 | Licence content | Is the file structurally valid, and is the requested feature in it? |
| 6 | Tool behaviour | Did checkout succeed, and does the tool then work? |

## 2. Localise by error code, not by symptom

| Error | Meaning | Layer | First check |
|---|---|---|---|
| `-15,570` | cannot connect to the licence server | 2–3 | `lmstat -a -c <port>@<host>`; `ss -ltnp` for the port |
| `-7,10015` / `-16,10009` | no socket / reset from the vendor daemon | 4 | is the daemon process alive; read the `lmgrd` log |
| daemon `exited with status 255` | **server-side rejection of the licence file** | 5 | daemon log line immediately before the exit |
| `-114,582` | `SIGN=` keyword required but missing | 5 | the file has no signed certificate for the feature |
| `-8,523` | licence key and data do not match (file altered after signing) | 5 | was the file edited after generation |
| `-96` / `-5` / `-9` | feature missing / expired / wrong hostid class | 5 | `lmstat -a` feature list; hostid form |

Rule: a daemon that starts and then exits is a **content** failure, not a network failure. A
daemon that never appears is a **start** failure. Both look like "no socket" from the client.

## 3. Order of operations (cheapest first, one layer per step)

```bash
# 1. server + daemon state (does not touch the licence)
lmstat -a -c <port>@<host>

# 2. licence file structure (Synopsys; Cadence has no equivalent gate)
sssverify <licence-file>

# 3. client-side feature trace
FLEXLM_DIAGNOSTICS=10 SNPSLMD_LICENSE_FILE=<port>@<host> <tool> -f /tmp/probe.tcl
#    Synopsys writes /tmp/.fc_lic_dbg.log.gz — it lists every feature and succeeded/failed

# 4. only now touch configuration: port, hostid form, SERVER/DAEMON lines

# 5. gate the result with an exit code, not a screenshot
bash scripts/wsl-scl-smoke-test.sh   # exits 0 only on a real checkout
```

`lmstat` alone answers most questions: server UP, daemon UP, feature present, seats free.

## 4. Configuration rules

- **Hostid form matters.** Use the value the licence tool reports
  (`lmutil lmhostid`), not a MAC read from the interface — they can differ in format and
  enumeration.
- **`DAEMON` needs a name and optionally a path**: `DAEMON snpslmd /full/path/snpslmd`.
  A bare path in the name field is parsed as a truncated name.
- **Port lives in the `SERVER` line** and is not part of any signature; changing it does not
  invalidate a licence.
- **Signatures bind fields.** In FLEXlm-based vendor schemes the integrity/certificate block
  covers the licence content (including hostid). Any edit to those fields is a content change,
  and `sssverify`-style checkers will report it. Verify after every edit instead of assuming.
- **One variable per attempt.** Record expected vs observed for each change.

## 5. What actually wastes time (measured here)

| Anti-pattern | Cost |
|---|---|
| Debugging the application when the *launch* was wrong | hours; the tool was working (Fusion doc §5.7) |
| Trusting `DBUS_SESSION_BUS_ADDRESS` / `SNPSLMD_LICENSE_FILE` without probing the target | GUIs exit ~18 s after opening |
| Reading the log's last line instead of the line before the failure | misattributes content failures to networking |
| Editing a signed licence, then chasing the resulting error as "a different bug" | two extra failure modes (`-8,523`, garbled-integrity) |
| Accepting a screenshot as verification | two retractions in one session |

## 6. Tooling on this host

| Tool | Use |
|---|---|
| `/opt/synopsys/tools/scl/2025.03/linux64/bin/lmutil` | `lmhostid`, `lmstat`, `lmcksum`, `lmdiag` |
| `/opt/synopsys/tools/scl/2025.03/linux64/bin/sssverify` | licence integrity report (Synopsys) |
| `scripts/wsl-scl-license-server.sh` | start / stop / status the served licence |
| `scripts/wsl-scl-smoke-test.sh` | exit-code gate for a real checkout |
| `scripts/fc-start.sh` | launcher that checks licence, instance and session bus first |

See also [synopsys-scl-2025.03.md](synopsys-scl-2025.03.md) for the concrete server setup on
this host.
