# Windows setup overview

[繁體中文](../../zh-TW/windows/00-overview.md)

From a machine with Windows 11 installed, to a working agentic development
environment.

> **A note on the Chinese in these pages.** Settings-app paths are quoted in
> Traditional Chinese — 「電源和電池」, 「進入睡眠狀態＝永不」 — because that is
> what is on the screen of the machine being configured. Translating them would
> make the steps impossible to follow. Each one has an English gloss beside it.

## Order

The numbers are the order. Each step runs and verifies on its own; you do not
have to do them in one sitting.

| Step | Covers | Elevation | How to verify |
|---|---|---|---|
| [10](10-os-baseline.md) | Activation, long paths, optional features, OpenSSH, power | Partly | `Enable-WindowsFeatures.ps1 -WhatIf`, `Set-SystemTweaks.ps1 -WhatIf` |
| [20](20-desktop-explorer.md) | Personalisation, taskbar, privacy, File Explorer | Partly | `Set-SystemTweaks.ps1 -WhatIf` |
| [30](30-terminal-shell.md) | Windows Terminal, PowerShell, execution policy | No | `Set-TerminalProfile.ps1 -WhatIf` |
| [40](40-software.md) | Packages, Office, Firefox, build tools, fonts | Per-package UAC | `Install-Packages.ps1 -WhatIf` |
| [50](50-agentic-layer.md) | AGENTS.md fan-out, per-CLI configuration | For symlinks | `Install-AgenticLayer.ps1 -WhatIf` |

When you are done, one command tells you where you stand:

```powershell
./scripts/windows/Test-AdeDrift.ps1
```

## Three rules to know first

**Run `-WhatIf` first.** Every apply script supports it and will list exactly
what it intends to change without changing it. Read that, then drop the flag.

**Scripts never elevate themselves.** When Administrator is required, a script
prints the exact re-launch command and exits with code 3. It does not raise its
own UAC prompt — a script that opens an elevated window on your behalf moves the
audit trail into a window you did not open.

**Scripts never uninstall anything.** `Install-Packages.ps1` only fills gaps. A
sync tool that treats "installed but undeclared" as "remove" would wipe a
working machine on its first run. To review what is installed but unmanaged, use
`Test-AdeDrift.ps1 -IncludeUndeclared`.

## Prerequisites

- Windows 11 (build 22000+). The manifests were written against
  **10.0.26200 Pro, zh-TW**; other builds run, but the scripts warn that the
  registry surface may differ.
- PowerShell 7+. Windows PowerShell 5.1 is not enough.
- winget (App Installer). Built into Windows 11 — but *not* present in Windows
  Sandbox.

## Manual items

Some things have no stable machine-readable form, and automating them anyway
just produces a script that breaks. Those stay in prose — and they appear in the
`Test-AdeDrift.ps1` report marked `MANUAL`, so they are **listed, not dropped**:

- USB 省電模式 (USB selective suspend) — per-device, in Device Manager
- 鎖定畫面小工具 (lock-screen widgets)
- 開始 → 資料夾 (Start menu folders) — `VisiblePlaces` is an undocumented REG_BINARY blob
- 重新命名電腦 (rename this PC)
- 電池百分比 (battery percentage in the tray)
- Visual C++ Build Tools workload components
- Firefox `about:config` — semi-automated via `user.js`, see [40](40-software.md)

## Disclaimer

This is a record of how one personal machine is set up. It is not a general
installer.

- The `.reg` files under `assets/windows/registry/` write to **HKLM**: they
  affect every user on the machine and require elevation.
- The recommended execution policy here is `RemoteSigned`, not the
  `Unrestricted` in the original notes. Reasoning in [30](30-terminal-shell.md).
- The single most dangerous action described anywhere in this repository is the
  Office `setup.exe /configure`. It carries `<RemoveMSI/>`, and the original
  configuration targets a product this machine does not have. See
  [40](40-software.md).
- Read before you run.
