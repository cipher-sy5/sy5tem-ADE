# 30 — Terminal and shell

[繁體中文](../../zh-TW/windows/30-terminal-shell.md) ·
[← Desktop & Explorer](20-desktop-explorer.md) · [Next: software →](40-software.md)

## Windows Terminal

```powershell
./scripts/windows/Set-TerminalProfile.ps1 -WhatIf
./scripts/windows/Set-TerminalProfile.ps1
```

The script **merges** `assets/windows/terminal/settings.fragment.jsonc` into the
live file. It does not overwrite it: the live `settings.json` holds a
machine-specific `defaultProfile` GUID and dynamically generated profiles (WSL,
Azure Cloud Shell) that cannot be reconstructed from source. It backs the file
up as `settings.json.bak.yyyyMMdd-HHmmss` first.

### Why the original note never worked ⚠️

The original note says 100x24 and 預設值→外觀→字體＝SarasaMonoTC (defaults →
appearance → font). On this machine `profiles.defaults` is an empty object `{}`
— **neither setting ever reached the file.** There are two independent reasons:

**1. `initialCols` and `initialRows` are root-level settings**, not keys under
`profiles.defaults`. Putting them in the wrong place produces no error; it just
does nothing.

**2. The font face must be the family name `Sarasa Mono TC` (with spaces), not
the file name `SarasaMonoTC`.** A face name that does not resolve produces no
error and no warning — it silently falls back to Cascadia Mono.

The correct shape:

```jsonc
{
  "initialCols": 100,
  "initialRows": 24,
  "profiles": { "defaults": { "font": { "face": "Sarasa Mono TC", "size": 12 } } }
}
```

Confirm the family name on any machine:

```powershell
Add-Type -AssemblyName PresentationCore
[Windows.Media.Fonts]::SystemFontFamilies | Where-Object Source -like '*Sarasa*'
```

Where to get the font: `assets/windows/fonts/README.md` (winget does not carry it).

### 以系統管理員執行此設定檔 (run this profile as administrator)

That checklist item is `"elevate": true` on the PowerShell Core profile, and it
is **already set** on this machine. It is not in the fragment because the
profile GUID is machine-specific.

It is worth knowing what you chose: the default profile is elevated, so **every
new tab is Administrator**. That is also why the scripts in this repository test
for elevation themselves instead of assuming they do not have it.

## PowerShell

Every script requires **PowerShell 7+** (`#Requires -Version 7.0`). Windows
PowerShell 5.1 is not enough: JSONC parsing, `Get-Item`'s `LinkType`/`Target`,
and several operators used here all need 7.

This machine has **no PowerShell profile at all** (neither `$PROFILE` variant
exists), a two-line `.gitconfig` with no identity, and no `~/.ssh/config`. The
shell layer is greenfield — recorded deliberately, not omitted.

## Execution policy ⚠️ this deviates from the original note

The original note says:

```powershell
Set-ExecutionPolicy Unrestricted
```

**This repository recommends instead:**

```powershell
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser
```

The reasoning, spelled out so you can disagree with it:

- `RemoteSigned` blocks **unsigned scripts carrying the Mark-of-the-Web** — that
  is, anything that arrived as a download, a ZIP, or a mail attachment — while
  running your own local scripts freely.
- `Unrestricted` merely **prompts** and then runs them. For a public repository,
  "download the ZIP and run the scripts" is exactly the path worth defending.
- **`git clone` does not set the Mark-of-the-Web**, so `RemoteSigned` costs
  nothing for the intended workflow here. If you did download a ZIP, use
  `Get-ChildItem -Recurse | Unblock-File` — a deliberate act rather than a
  standing permission.
- `-Scope CurrentUser` leaves the LocalMachine policy alone, so other accounts
  and services are unaffected.

And be honest about the limit: **execution policy is not a security boundary**,
as Microsoft says itself. It is trivially bypassed. It stops accidents, not
attackers.

If you still want `Unrestricted`, it is your machine — it just stays here as a
manual step with a written risk note, rather than becoming a script default.

## WSL

One WSL2 distribution: `Ubuntu` (currently stopped).

```powershell
wsl -l -v
```

The Linux side is not written yet — see [linux/README.md](../linux/README.md).
