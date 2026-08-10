# sy5tem-ADE

**Agentic Dev Environment** —— 把一台裝好 Windows 的機器，變成能用的 agentic 開發環境的
完整紀錄：作業系統設定、軟體清單、以及六個 agent CLI 共用一份契約的佈線方式。

[English](README.md) · [開始 →](docs/zh-TW/windows/00-overview.md)

Linux 之後補（WSL2 Ubuntu 已經在機器上了）。

---

## ⚠️ 先讀這段

這是**一台個人機器**的設定紀錄，不是通用安裝程式。

1. **`assets/windows/registry/` 底下的 `.reg` 寫入 HKLM** —— 影響機器上所有使用者、
   需要提權、沒有單一使用者的退出選項。四支主要的都附了還原檔（原始的兩支沒有，
   是本次補的）。效果**不是永久的**：Windows 功能更新會重建那些機碼。
2. **執行原則建議 `RemoteSigned -Scope CurrentUser`**，不是原始筆記寫的 `Unrestricted`。
   理由與取捨寫在 [30-terminal-shell](docs/zh-TW/windows/30-terminal-shell.md)。
   同時也要說清楚：執行原則不是安全邊界。
3. **`slmgr.vbs /ato` 只對已注入的金鑰或 KMS 生效。本倉庫不含、也永遠不會含任何授權金鑰
   或啟用工具。**
4. **最危險的單一動作是 Office 的 `setup.exe /configure`。** 它帶 `<RemoveMSI/>`，
   而原始設定檔指定的產品與實機不符。見 [assets/windows/office/](assets/windows/office/README.md)。
5. **先跑 `-WhatIf`。** 每支 apply 腳本都支援。

---

## 這個倉庫是什麼、不是什麼

| | sy5tem-ADE（本倉庫） | sy5tem-dev-flow（另一個倉庫，私有） |
|---|---|---|
| 職責 | **機器怎麼從零長出來** | **工具棧怎麼被維運** |
| 內容 | OS 設定、套件清單、registry、終端機、agent 層佈線 | 上游 commit 追蹤、版本 pin governance、升級驗證 |
| 判準 | 「重灌後要重做一次」 | 「換機器不用重做，但每週都在動」 |

契約本體（那份 18 KB 的 `AGENTS.md`）住在第三個地方：一個 OneDrive 上、**沒有 remote**
的本機 git repo。本倉庫**引用**它，不收它的內容。

---

## 現況

誠實的表。❌ 就是還沒建成，不要當成已具備。

| 面 | 現況 |
|---|---|
| 漂移檢查 `Test-AdeDrift.ps1` | ✅ **已建成並實跑**。91 項檢查，唯讀、不需提權，離開碼 0 乾淨／1 有漂移／2 無法執行／3 有未量測項 |
| 套件真相來源 `manifest/packages.windows.jsonc` | ✅ 44 條，含 `state` 欄位（required／optional／planned／evaluated-out／unresolved） |
| 選用功能與 capability manifest | ✅ 4 個功能 + 2 個 capability，含對原始清單的更正 |
| 登錄檔／電源／字型／終端機 manifest | ✅ 18 條登錄檔 + 4 條電源 + 字型 + 終端機 + Office |
| apply 腳本（4 支） | 🟡 **已建成，`-WhatIf` 已驗證；未在乾淨機器上實跑過**。`Set-SystemTweaks`／`Enable-WindowsFeatures` 的實際寫入路徑只在本機驗證過 |
| agentic 層部署 `Install-AgenticLayer.ps1` | 🟡 已建成，`-WhatIf` 已驗證；**冪等性尚未用連跑兩次實測** |
| 雙語文件 | ✅ 6 篇 × 2 語言 + Linux 佔位 |
| 去識別化樣板 | ✅ Claude／Codex／Gemini／opencode 四份，路徑已參數化 |
| secret scan | ✅ **CI 已綠**。gitleaks 每次推送掃全歷史；倉庫本身也開啟了 GitHub secret scanning 與 push protection |
| 去識別化檢查 | ✅ **CI 已綠**。機器專屬識別字串在執行期推導、不寫進檢查器，所以 fork 的人也能用 |
| git 版控 | ✅ 已發佈於 <https://github.com/cipher-sy5/sy5tem-ADE> |
| Linux | ❌ 只有佔位頁 |

提交身分使用 GitHub 的 noreply 位址，真實 email 不會進入永久的公開歷史。

---

## 文件不等於實機

這個倉庫存在的理由，就是這兩件事永遠會分岔。以下是 2026-08-11 實機量測、
`Test-AdeDrift.ps1` 現在仍然會抓到的漂移：

| 項目 | 文件說 | 實機是 |
|---|---|---|
| `LongPathsEnabled` | 開啟 | **0**（從未套用） |
| 檔案總管 `LaunchTo` | 開啟以「本機」 | **未設定**（從未套用） |
| 關閉螢幕逾時（一般電源） | 30 分鐘 | **5 分鐘** |
| Windows Terminal `profiles.defaults` | 100x24 + SarasaMonoTC | **空物件 `{}`** —— 兩項都從未落到設定檔 |
| Python | 3.14 | **3.12.10** |
| 選用功能「Windows 子系統 Linux 版」 | 要開啟 | **停用，而且 WSL2 照常運作** —— 原始指示已過時 |
| Office 產品 | `O365ProPlusRetail` | **`O365HomePremRetail`** |
| 兩個 msstore ID | 不透明代號，無名稱 | ChatGPT 與 Perplexity AI（後者 winget 索引查無） |
| 兩行 `winget install … –silent` | 靜默安裝 | 那是 U+2013 全形連字號，**旗標從未生效** |

`標準文件 → 實機` 的差距不是靠再寫一次文件解決的，是靠一個每個月可以跑一次的離開碼。

```powershell
./scripts/windows/Test-AdeDrift.ps1
```

---

## 快速開始

```powershell
# 1. 現在這台機器跟宣告差多少？（唯讀、不需提權）
./scripts/windows/Test-AdeDrift.ps1

# 2. 還有哪些已安裝但沒納管的套件？
./scripts/windows/Test-AdeDrift.ps1 -IncludeUndeclared

# 3. 逐項套用，每一支都先看 -WhatIf
./scripts/windows/Install-Packages.ps1      -WhatIf
./scripts/windows/Enable-WindowsFeatures.ps1 -WhatIf   # 需提權才能真的改
./scripts/windows/Set-SystemTweaks.ps1       -WhatIf
./scripts/windows/Set-TerminalProfile.ps1    -WhatIf
./scripts/windows/Install-AgenticLayer.ps1   -WhatIf
```

---

## 目錄

```
docs/{en,zh-TW}/windows/   00 總覽 · 10 OS · 20 桌面 · 30 終端機 · 40 軟體 · 50 agentic
docs/{en,zh-TW}/linux/     佔位
manifest/*.windows.jsonc   真相來源（JSONC —— PowerShell 7 原生可讀，零相依）
scripts/lib/               AdeCommon.psm1
scripts/windows/           Test-AdeDrift + 4 支 apply + agentic 部署
assets/windows/            registry · terminal · office · firefox · fonts
templates/agentic/         去識別化樣板 + 契約快照
```

---

## 授權

MIT，見 [LICENSE](LICENSE)。

**本授權不涵蓋第三方軟體。** 本倉庫記錄安裝與設定方式，不重新散布任何第三方檔案：
Microsoft Windows／Microsoft 365／Office Deployment Tool 適用 Microsoft 條款；
Sarasa Gothic 字型適用 SIL OFL 1.1；所有透過 winget 或 Store 安裝的套件各自適用其授權。
