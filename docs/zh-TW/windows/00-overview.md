# Windows 初始化總覽

[English](../../en/windows/00-overview.md)

從一台裝好 Windows 11 的機器，到一個能用的 agentic 開發環境。

## 執行順序

編號代表順序。每一步都可以獨立跑、獨立驗證，不必一次做完。

| 步驟 | 內容 | 需提權 | 驗證方式 |
|---|---|---|---|
| [10](10-os-baseline.md) | 啟用、長路徑、選用功能、OpenSSH、電源 | 部分 | `Enable-WindowsFeatures.ps1 -WhatIf`、`Set-SystemTweaks.ps1 -WhatIf` |
| [20](20-desktop-explorer.md) | 個人化、工作列、隱私、檔案總管 | 部分 | `Set-SystemTweaks.ps1 -WhatIf` |
| [30](30-terminal-shell.md) | Windows Terminal、PowerShell、執行原則 | 否 | `Set-TerminalProfile.ps1 -WhatIf` |
| [40](40-software.md) | 套件、Office、Firefox、Build Tools、字型 | 每個套件自行提示 | `Install-Packages.ps1 -WhatIf` |
| [50](50-agentic-layer.md) | AGENTS.md 扇出、各 CLI 設定 | symlink 需要 | `Install-AgenticLayer.ps1 -WhatIf` |

全部做完後，用一個指令確認：

```powershell
./scripts/windows/Test-AdeDrift.ps1
```

## 三個必須先知道的規則

**一、先跑 `-WhatIf`。** 每支 apply 腳本都支援 `-WhatIf`，會列出它打算改什麼、卻不改。
先看過再拿掉旗標。

**二、腳本不會自己提權。** 需要系統管理員權限時，腳本會告訴你確切的重新啟動指令並
以離開碼 3 結束。它不會自己彈 UAC —— 一支自己開提權視窗的腳本，會把稽核軌跡搬到
你沒打開的那個視窗裡。

**三、腳本不解除安裝任何東西。** `Install-Packages.ps1` 只補缺的。把「已安裝但未宣告」
當成「該移除」的同步工具，第一次跑就會清掉一台能用的機器。要檢視未納管的套件，
用 `Test-AdeDrift.ps1 -IncludeUndeclared`。

## 前提

- Windows 11（build 22000 以上）。本倉庫的 manifest 是對著 **10.0.26200 專業版、zh-TW**
  寫的；其他 build 會跑，但腳本會警告登錄檔面可能不同。
- PowerShell 7 以上。Windows PowerShell 5.1 不夠。
- winget（應用程式安裝程式）。Windows 11 內建，但在 Windows 沙箱裡沒有。

## 手動項目

有些東西沒有穩定的機器可讀形式，硬要自動化只會做出一個會壞的腳本。這些一律留在文件裡，
並且會出現在 `Test-AdeDrift.ps1` 的報告中，標記為 `MANUAL` —— **有列出來，不是被丟掉**：

- USB 省電模式（逐裝置設定，在裝置管理員）
- 鎖定畫面小工具
- 開始功能表的「資料夾」（`VisiblePlaces` 是未公開的 REG_BINARY blob）
- 重新命名電腦
- 電池百分比顯示
- Visual C++ Build Tools 的工作負載元件
- Firefox 的 `about:config`（有 `user.js` 的半自動路徑，見 [40](40-software.md)）

## 免責

這是一台個人機器的設定紀錄，不是通用安裝程式。

- `assets/windows/registry/` 底下的 `.reg` 寫入 **HKLM**，影響機器上所有使用者，且需要提權。
- 執行原則的建議值是 `RemoteSigned`，不是原始筆記寫的 `Unrestricted`。理由見 [30](30-terminal-shell.md)。
- 最危險的單一動作是 Office 的 `setup.exe /configure`。它帶 `<RemoveMSI/>`，而原始設定檔
  指定的產品與實機不符。見 [40](40-software.md)。
- 先讀再跑。
