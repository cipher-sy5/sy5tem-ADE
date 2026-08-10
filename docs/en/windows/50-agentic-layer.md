# 50 — The agentic layer

[繁體中文](../../zh-TW/windows/50-agentic-layer.md) ·
[← Software](40-software.md) · [Overview →](00-overview.md)

This is the most valuable and least obvious part of the machine: **one
`AGENTS.md`, reached by six tools through five different mechanisms.** The
original `軟體配置.txt` did not mention it at all — so a reinstall would lose it,
and no installer rebuilds it for you.

Full detail in
[`templates/agentic/README.md`](../../../templates/agentic/README.md). This page
covers how and why.

```powershell
./scripts/windows/Install-AgenticLayer.ps1 -WhatIf
./scripts/windows/Install-AgenticLayer.ps1
```

Idempotent: **run it twice and the second run must report zero changes.** That
is the acceptance test for this script.

## The fan-out

| Target | Mechanism |
|---|---|
| `~/.claude/CLAUDE.md` | `@~/…/AGENTS.md` import (a relative path works) |
| `~/.codex/AGENTS.md` | **NTFS symlink** |
| `~/.copilot/copilot-instructions.md` | **NTFS symlink** |
| `~/.gemini/GEMINI.md` | `@` import, **absolute path required** |
| `~/.config/opencode/opencode.json` | `"instructions": [ … ]` |

The contract itself lives in `$env:OneDrive\_sy5tem-agentic\AGENTS.md` — a
separate local git repository with **no remote**. This repository *references*
that path; it never vendors its contents. The absence of a remote is deliberate,
not a to-do.

## The symlink problem

Creating an NTFS symlink needs **Developer Mode or elevation**. On this machine
Developer Mode is **off** (`HKLM:\…\AppModelUnlock\AllowDevelopmentWithoutDevLicense`
does not exist), so those two symlinks were created from an elevated shell.

The script detects this and degrades in a stated order:

1. already a symlink pointing at the right target → leave it (`OK`)
2. Developer Mode on, or currently elevated → create a symlink
3. otherwise → same-volume hardlink, **with a warning**
4. otherwise → plain copy, marked `Degraded`

A hardlink works, but it breaks if OneDrive replaces the file during a sync and
interacts badly with Files On-Demand placeholders — it is a fallback, not an
equal. For real symlinks: Settings → 系統 → 開發人員專用 → 開發人員模式
(System → For developers → Developer Mode), or re-run elevated.

When the script replaces an existing link it calls `.Delete()` on the link
object rather than `Remove-Item -Recurse` — recursively deleting a directory
link can delete the **target's** contents.

## Committed vs. documented

**Committed (de-identified)**: `claude/settings.json` (verified to contain no
secrets and no user paths, so it goes in as-is),
`codex/config.toml.template` (**hand-written subset only**),
`gemini/GEMINI.md.template`, `opencode/opencode.json.template`,
`AGENTS.example.md` (a snapshot).

**Documented but never committed**: every credential file (the list is in
`templates/agentic/README.md`), the Herdr hook scripts it installs into four
tools (overwritten on reinstall), and the cc-switch skill-sync mechanism along
with its database (which holds API keys).

Why `.codex/config.toml` is only a subset: about half the live file is written
by Codex itself — runtime executable paths, a named pipe GUID, a trusted-client
SHA256 allowlist, per-project trust entries, hook hash pins. All of that changes
on every runtime update and identifies one machine; copying it to another
machine breaks Codex rather than configuring it.

## The snapshot will rot, visibly and on purpose

`templates/agentic/AGENTS.example.md` is a **snapshot, not a sync source**. It is
byte-identical to the canonical `AGENTS.md` as of 2026-08-11, and it will drift.

`Test-AdeDrift.ps1` compares the two SHA256 hashes and reports `INFO` when they
diverge. **No sync tool is built for this** — that would create a third source of
truth. Visible rot beats quiet rot.

## cc-switch and Herdr: do not fight them

**cc-switch** is the de-facto orchestrator of this layer: it starts at login,
switches providers across eight apps, and with
`skillStorageLocation: "cc_switch"` + `skillSyncMethod: "auto"` fans the
canonical skill store out to `.claude/skills`, `.codex/skills`, `.grok/skills`
and `.cursor/skills-cursor`. Writing a second sync would just fight it. Set
those two options in the cc-switch GUI and leave it alone.

**Herdr** installs near-identical hook scripts into four tools and **overwrites
them on reinstall**. So the order is: run `Install-AgenticLayer.ps1` first,
install Herdr **after**.

### Known orphan ⚠️

`~/.codex/skills/writing-for-agents` exists **only** on the Codex side and is not
in the canonical store. A rebuild that restores only the store loses it. Decide
explicitly — promote it into the store, or accept that it is Codex-local — rather
than discovering it missing after a reinstall.

## Known defects, inherited not introduced

Two problems found while writing this up. Neither is fixed here; both are
recorded so a future rebuild does not faithfully reproduce a bug:

- `~/.claude/hooks/herdr-agent-state.ps1` exists, but
  `~/.claude/settings.json` has no `hooks` block — unlike Codex, which wires it
  through `hooks.json` with a hash pin, **the Claude copy is never invoked**.
- `~/.config/opencode/opencode.json` pins an old Codex runtime hash and very
  likely points at a path that no longer exists.
