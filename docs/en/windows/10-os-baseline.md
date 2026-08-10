# 10 — OS baseline

[繁體中文](../../zh-TW/windows/10-os-baseline.md) ·
[← Overview](00-overview.md) · [Next: desktop & Explorer →](20-desktop-explorer.md)

## Activation

```
slmgr.vbs /ato
```

Only does anything against a key that is **already injected**, or a KMS host.
**This repository contains no product keys or activation tooling, and never
will.**

Better than running it blind — check the state first, no elevation needed:

```powershell
Get-CimInstance SoftwareLicensingProduct -Filter "PartialProductKey IS NOT NULL" |
  Select-Object Name, LicenseStatus     # LicenseStatus 1 = Licensed
```

## Long paths

The original checklist says 設定 → 系統 → 進階 → 檔案總管 → 啟用長路徑
(Settings → System → Advanced → File Explorer → enable long paths).
**It has said so for months and was never applied** — measured
`LongPathsEnabled = 0`.

It lifts the 260-character `MAX_PATH` limit, but **only for applications that
opt in through their manifest** — git, Node and Python 3.6+ do; plenty of older
software does not.

```powershell
./scripts/windows/Set-SystemTweaks.ps1 -Scope Machine -WhatIf   # look first
./scripts/windows/Set-SystemTweaks.ps1 -Scope Machine           # needs elevation
```

Or import `assets/windows/registry/enable-long-paths.reg`; the undo is
`disable-long-paths.reg`. **A reboot is required before it takes effect.**

## Optional features ⚠️ the original checklist is wrong here

The original checklist tells you to enable three: Hyper-V, Virtual Machine
Platform, and 「Windows 子系統 Linux 版」 (Windows Subsystem for Linux). What the
machine actually reports:

| Feature | Actual | Declared here |
|---|---|---|
| `VirtualMachinePlatform` | Enabled | Enabled (required) |
| `Microsoft-Windows-Subsystem-Linux` | **Disabled** | **Disabled** |
| `Microsoft-Hyper-V-All` | **Disabled** | **Disabled** (opt-in) |
| `Containers-DisposableClientVM` (Sandbox) | Disabled | Disabled (opt-in) |

**WSL2 works fine in that configuration** — `wsl -l -v` reports Ubuntu on
version 2. The reason is that the installed WSL is the **Store/MSIX
`Microsoft.WSL`**, which does not use the legacy in-box subsystem and needs only
`VirtualMachinePlatform`. So that line in the original checklist is out of date;
following it just enables a feature nothing uses.

Hyper-V is left off by default for two reasons: it changes the behaviour of
**every other** hypervisor on the machine, and the original note already flagged
a "VM env conflict" against Docker Desktop. When you genuinely need Hyper-V VMs:

```powershell
./scripts/windows/Enable-WindowsFeatures.ps1 -IncludeOptIn    # elevated, needs a reboot
```

> Always read feature state with `Get-CimInstance Win32_OptionalFeature`.
> `Get-WindowsOptionalFeature -Online` throws 「類別未登錄」 (class not
> registered) under **non-elevated pwsh 7** and hangs past 120 seconds.
> `Get-WindowsCapability` behaves the same way. This is not a performance
> problem — it does not come back.

## OpenSSH Server

```
dism.exe /Online /Add-Capability /CapabilityName:OpenSSH.Server
```

**Already done** on this machine: the capability is installed and `sshd` is
Running/Automatic. (`ssh-agent` is Stopped/Disabled, which is fine — GitHub auth
here goes through `gh` over HTTPS and there is no SSH keypair.)

The original checklist stops at the dism line and **never mentions the service
start type** — which is the part that decides whether SSH still works after a
reboot. `Enable-WindowsFeatures.ps1` checks both.

```powershell
Get-Service sshd, ssh-agent | Select-Object Name, Status, StartType
```

## Power

Original checklist: 一般電源 關閉螢幕＝30 分鐘 (screen off after 30 min on AC),
進入睡眠狀態＝永不 (never sleep), 關閉螢幕會使我的電腦＝不要執行任何動作
(power button does nothing).

Measured: **screen off is 5 minutes, not 30** (`VIDEOIDLE` AC index `0x12c` =
300 s). Sleep = never already matches.

None of this needs clicking through the Settings app:

```powershell
./scripts/windows/Set-SystemTweaks.ps1 -Scope User -WhatIf
```

Underneath: `powercfg /change monitor-timeout-ac 30` and
`standby-timeout-ac 0`.

The button behaviours (`SUB_BUTTONS` / `PBUTTONACTION` / `LIDACTION`) are marked
`verify_before_use` in the manifest and report as `MANUAL`: confirm those
aliases on your build with `powercfg /query SCHEME_CURRENT SUB_BUTTONS` before
enabling them. An honest manual item beats an unverified automation.

> When reading `powercfg` output, match the hex value `0x[0-9a-f]{8}` and
> **never the label** — labels are localised. Do not pick hex values by
> position either: the minimum/maximum/increment lines above also match, and how
> many of them there are varies by setting.

## Left manual

- **USB 省電模式＝關閉 (USB selective suspend off)** — per-device, on the Power
  Management tab of each USB Root Hub in Device Manager. There is no stable
  machine-wide switch.
- **重新命名電腦 (rename this PC)** — a personal choice, and it needs a reboot.
