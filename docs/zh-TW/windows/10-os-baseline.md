# 10 — 作業系統基礎

[English](../../en/windows/10-os-baseline.md) ·
[← 總覽](00-overview.md) · [下一步：桌面與檔案總管 →](20-desktop-explorer.md)

## 啟用

```
slmgr.vbs /ato
```

只對**已經注入的金鑰或 KMS 主機**生效。**本倉庫不含、也永遠不會含任何授權金鑰
或啟用工具。**

比盲下指令好的做法是先確認狀態（不需提權）：

```powershell
Get-CimInstance SoftwareLicensingProduct -Filter "PartialProductKey IS NOT NULL" |
  Select-Object Name, LicenseStatus     # LicenseStatus 1 = 已授權
```

## 長路徑

原始檢查清單寫「設定 → 系統 → 進階 → 檔案總管 → 啟用長路徑」。
**這條寫了好幾個月，實機從未套用**（實測 `LongPathsEnabled = 0`）。

它解除 260 字元的 `MAX_PATH` 限制，但**只對 manifest 有宣告的程式生效** ——
git、Node、Python 3.6+ 都在內，很多舊程式不在。

```powershell
./scripts/windows/Set-SystemTweaks.ps1 -Scope Machine -WhatIf   # 先看
./scripts/windows/Set-SystemTweaks.ps1 -Scope Machine           # 需提權
```

也可以直接匯入 `assets/windows/registry/enable-long-paths.reg`（還原檔是
`disable-long-paths.reg`）。**需要重開機才會生效。**

## 選用功能 ⚠️ 原始清單這裡是錯的

原始檢查清單叫你開三個：Hyper-V、Virtual Machine Platform、Windows 子系統 Linux 版。
實機量測的結果是：

| 功能 | 實際 | 本倉庫宣告 |
|---|---|---|
| `VirtualMachinePlatform` | 啟用 | 啟用（必要） |
| `Microsoft-Windows-Subsystem-Linux` | **停用** | **停用** |
| `Microsoft-Hyper-V-All` | **停用** | **停用**（opt-in） |
| `Containers-DisposableClientVM`（沙箱） | 停用 | 停用（opt-in） |

**WSL2 在這樣的組合下運作正常** —— `wsl -l -v` 回報 Ubuntu、版本 2。原因是機器上裝的是
**Store／MSIX 版的 `Microsoft.WSL`**，它不使用 legacy 的 in-box 子系統，只需要
`VirtualMachinePlatform`。所以原始清單那條指示已經過時；照著開只會多開一個沒在用的功能。

Hyper-V 預設不開，理由有二：它會改變機器上**其他所有** hypervisor 的行為；而且原始筆記
自己就對 Docker Desktop 註記過「VM env conflict」。真的需要 Hyper-V 虛擬機時：

```powershell
./scripts/windows/Enable-WindowsFeatures.ps1 -IncludeOptIn    # 需提權，需重開機
```

> 讀取功能狀態一律用 `Get-CimInstance Win32_OptionalFeature`。
> `Get-WindowsOptionalFeature -Online` 在**非提權的 pwsh 7** 下會拋「類別未登錄」
> 並卡超過 120 秒。`Get-WindowsCapability` 同樣。這不是效能問題，是根本不會回來。

## OpenSSH Server

```
dism.exe /Online /Add-Capability /CapabilityName:OpenSSH.Server
```

實機**已經完成**：capability 已安裝，`sshd` 是 Running／Automatic
（`ssh-agent` 是 Stopped／Disabled，這樣沒問題 —— 本機的 GitHub 認證走 `gh` 的 HTTPS，
沒有 SSH 金鑰對）。

原始清單只寫到 dism 那一行，**沒提服務啟動型態** —— 而那才是決定重開機後 SSH 還通不通的
關鍵。`Enable-WindowsFeatures.ps1` 會把兩者都檢查。

```powershell
Get-Service sshd, ssh-agent | Select-Object Name, Status, StartType
```

## 電源

原始清單：一般電源 關閉螢幕＝30 分鐘、進入睡眠狀態＝永不、
關閉螢幕會使我的電腦＝不要執行任何動作。

實測：**關閉螢幕是 5 分鐘，不是 30**（`VIDEOIDLE` AC 索引 `0x12c` = 300 秒）；
睡眠＝永不已符合。

這幾項都可以自動化，不必在設定 App 裡點：

```powershell
./scripts/windows/Set-SystemTweaks.ps1 -Scope User -WhatIf
```

底層指令是 `powercfg /change monitor-timeout-ac 30` 與 `standby-timeout-ac 0`。

按鈕行為（`SUB_BUTTONS` / `PBUTTONACTION` / `LIDACTION`）在 manifest 裡標了
`verify_before_use`，會被報成 `MANUAL`：這幾個別名要先在你的 build 上用
`powercfg /query SCHEME_CURRENT SUB_BUTTONS` 確認過再啟用。寧可留一條誠實的手動項，
也不要一條沒驗證過的自動化。

> 讀 `powercfg` 輸出時只認 `0x[0-9a-f]{8}` 這個 16 進位值，**不要認標籤** ——
> 標籤是在地化的（zh-TW 印「目前的 AC 電源設定索引」）。也不要用位置去數第幾個 hex：
> 上方的最小值／最大值／增量行也會match，而且行數依設定而異。

## 留給手動的

- **USB 省電模式＝關閉** —— 逐裝置設定，在裝置管理員裡每個 USB Root Hub 的
  「電源管理」分頁。沒有穩定的全機開關。
- **重新命名電腦** —— 個人化決定，且需要重開機。
