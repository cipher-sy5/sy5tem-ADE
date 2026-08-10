# The agentic layer

One 18 KB `AGENTS.md` is reached by six tools through five different mechanisms.
That fan-out is the most valuable and least obvious thing on this machine, and
it is the part no installer will rebuild for you.

一份 18 KB 的 `AGENTS.md`，被六個工具用五種不同機制取用。這個扇出是整台機器上
最有價值、也最不明顯的部分，而且沒有任何安裝程式會幫你重建它。

## The fan-out / 扇出

| Target | Mechanism |
|---|---|
| `~/.claude/CLAUDE.md` | `@~/…/AGENTS.md` import (relative path works) |
| `~/.codex/AGENTS.md` | **NTFS symlink** |
| `~/.copilot/copilot-instructions.md` | **NTFS symlink** |
| `~/.gemini/GEMINI.md` | `@` import, **absolute path required** |
| `~/.config/opencode/opencode.json` | `"instructions": [ … ]` |

`scripts/windows/Install-AgenticLayer.ps1` builds all five, idempotently.

### The symlink problem

Creating an NTFS symlink needs either Developer Mode or elevation. On the
machine this was written from, Developer Mode is **off**
(`HKLM:\…\AppModelUnlock\AllowDevelopmentWithoutDevLicense` does not exist),
so those two symlinks were created from an elevated shell.

The script detects this and degrades in a stated order — symlink, then
same-volume hardlink, then a plain copy marked `Degraded` — rather than failing
silently. A hardlink works but breaks if OneDrive replaces the file during a
sync, so it is a fallback, not an equal.

建立 NTFS symlink 需要開發人員模式或提權，而本機開發人員模式是關的 ——
所以那兩條連結當初是在提權 shell 裡建的。腳本會偵測並依序降級
（symlink → 同磁碟區 hardlink → 純複製並標記 Degraded），不會靜默失敗。

## What is in this folder / 這裡有什麼

| File | Note |
|---|---|
| `AGENTS.example.md` | **A snapshot, not a sync source.** Byte-identical to the canonical `AGENTS.md` as of 2026-08-11. It will drift. `Test-AdeDrift.ps1` compares its hash against the canonical file and reports `INFO` when they diverge, so the rot is visible instead of quiet. |
| `claude/settings.json` | Committed as-is. Verified to contain no secrets and no user paths. |
| `codex/config.toml.template` | The hand-written subset only. See the file's own header for what was excluded and why. |
| `gemini/GEMINI.md.template` | `{{AGENTS_MD}}` placeholder. |
| `opencode/opencode.json.template` | `instructions` array only. |

`AGENTS.example.md` 是**快照，不是同步來源**，會隨時間偏離；漂移檢查會比對雜湊
並在偏離時報 `INFO`，讓腐化看得見。

## Vendor-managed — documented, never vendored / 廠商管理，只記錄不收檔

These files exist on the machine but this repository does not own them. Editing
them is pointless: the vendor overwrites them on reinstall.

- **Herdr** installs near-identical hook scripts into four tools
  (`.claude/hooks/`, `.codex/`, `.config/opencode/plugins/`, plus a `herdr`
  skill replicated into `.claude/skills`, `.agents/skills`, `.grok/skills`).
  Record the install command, not the files. **Run Herdr's installer after
  `Install-AgenticLayer.ps1`**, because it will clobber hooks.
- **cc-switch** owns skill distribution. With
  `skillStorageLocation: "cc_switch"` and `skillSyncMethod: "auto"` it fans the
  canonical skill store out to `.claude/skills`, `.codex/skills`,
  `.grok/skills` and `.cursor/skills-cursor`. Reimplementing that sync would
  just fight it. Set the two options in the cc-switch GUI and let it work.

### Known orphan / 已知孤兒 ⚠️

`~/.codex/skills/writing-for-agents` exists **only** on the Codex side and is
not in the canonical cc-switch store. A rebuild that restores only the store
loses it. Either promote it into the store or accept that it is Codex-local —
but decide, rather than discovering it missing after a reinstall.

`~/.codex/skills/writing-for-agents` 只存在於 Codex 側、不在正典 store，
重灌時只還原 store 就會弄丟它。請明確裁決，不要重灌後才發現。

## Never committed / 絕不入庫

Paths, not contents. Knowing which files to avoid is itself useful to anyone
rebuilding a comparable setup — every one of these holds live credentials:

只記路徑，不記內容。以下每一個都存有實際憑證：

| Path | Holds |
|---|---|
| `~/.claude/.credentials.json` | Claude Code OAuth credentials |
| `~/.claude.json` | `oauthAccount`, `userID`, `machineID` |
| `~/.codex/auth.json`, `~/.codex/.sandbox-secrets/` | Codex credentials |
| `~/.gemini/oauth_creds.json`, `~/.gemini/google_accounts.json` | Google OAuth |
| `~/.cc-switch/cc-switch.db` and its `backups/` | **provider API keys** |
| `~/.cc-switch/codex_oauth_auth.json` | Codex OAuth token |
| `~/.cursor/cli-config.json` | embedded account email and auth ID |
| `~/.copilot/config.json` | auto-managed, carries the GitHub account |

All of these are covered by the repository `.gitignore` at any depth, so even
`cp -r ~/.claude .` cannot turn into a commit by accident.

## Known defects, inherited not introduced / 既有缺陷，非本次引入

- `~/.claude/hooks/herdr-agent-state.ps1` exists, but `~/.claude/settings.json`
  has no `hooks` block — so unlike Codex (which wires it through `hooks.json`
  with a hash pin), **the Claude copy is never invoked.**
- `~/.config/opencode/opencode.json` pins an old Codex runtime hash and very
  likely points at a deleted path.

Neither is fixed here. They are recorded so that a future rebuild does not
faithfully reproduce a bug.

兩者本次都不修，只記錄下來 —— 免得將來重建時忠實地把 bug 一起重建。
