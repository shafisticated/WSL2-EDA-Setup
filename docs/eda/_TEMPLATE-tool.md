---
doc: template
vendor: <Vendor>
tool: <Tool>
version: <Version>
platform: RHEL 8.10 (WSL2)
status: planned
last-verified: <YYYY-MM-DD>
---

# <Vendor> <Tool> <Version> — Setup

Host-wide facts live in [00-host-wsl-rhel8.md](00-host-wsl-rhel8.md). Do not restate them.

---

## 1. Platform support

| Requirement | Source | Host |
|---|---|---|
| <OS versions> | <vendor URL / media README> | <state> |
| <arch / libs> | <source> | <state> |

Mark anything not backed by a vendor source as `inferred`.

---

## 2. Gaps

### 2.1 Already satisfied

<list, or "none">

### 2.2 To apply — packages

```bash
sudo dnf install -y <pkgs>
```

| Package | Provides | Why / source |
|---|---|---|

### 2.3 To apply — kernel and limits

| Setting | Current | Target | Why |
|---|---|---|---|

### 2.4 Deliberately not installed

| Item | Why not |
|---|---|

---

## 3. Install flow

```bash
# 1. stage media on ext4 (never /mnt/d)
# 2. installer / bootstrap
# 3. product install as non-root
# 4. vendor validator
```

---

## 4. Environment

```csh
# ~/.cshrc
```

Licensing model: <node-locked hostid | served port@host | local daemon>

---

## 5. Verification

| Check | Expected | Observed |
|---|---|---|

Paste real command output. "Works" is not verification.

---

## 6. Known issues

| Issue | Cause | Handling |
|---|---|---|

---

## 7. Change log

| Date | Change |
|---|---|
| <YYYY-MM-DD> | Initial doc created; status `planned` |
