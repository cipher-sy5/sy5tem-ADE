# 20 — 桌面、工作列與檔案總管

[English](../../en/windows/20-desktop-explorer.md) ·
[← 作業系統基礎](10-os-baseline.md) · [下一步：終端機與 Shell →](30-terminal-shell.md)

設定 App 裡的調整，大約三分之二有機器可讀的登錄檔對應，寫在
`manifest/tweaks.windows.jsonc`；其餘留在本頁的手動段落。

```powershell
./scripts/windows/Set-SystemTweaks.ps1 -WhatIf          # 先看
./scripts/windows/Set-SystemTweaks.ps1 -Scope User      # 不需提權
./scripts/windows/Set-SystemTweaks.ps1 -Scope Machine   # 需提權
```

Shell 相關的調整改完要重啟 explorer 才會顯示。腳本**不會**自動幫你重啟 ——
在你不知情時砍掉 shell 是很不友善的行為。要的話加 `-RestartExplorer`。

## 可自動化的部分

| 設定 App 位置 | 值 | 實機狀態 |
|---|---|---|
| 個人化 → 色彩 → 在標題列與視窗框線上顯示輔色 | `DWM\ColorPrevalence = 1` | 已套用 |
| 個人化 → 工作列 → 搜尋 = 隱藏 | `Search\SearchboxTaskbarMode = 0` | 已套用 |
| 個人化 → 工作列 → 工作檢視 = 關閉 | `Advanced\ShowTaskViewButton = 0` | 已套用 |
| 個人化 → 工作列 → 小工具 = 關閉 | `Advanced\TaskbarDa = 0` | 已套用 |
| 個人化 → 開始 → 建議項目 = 關閉 | `Advanced\Start_IrisRecommendations = 0` | 已套用 |
| 個人化 → 開始 → 最近開啟的項目 = 關閉 | `Advanced\Start_TrackDocs = 0` | 已套用 |
| 隱私權 → 一般 → 廣告 ID = 關閉 | `AdvertisingInfo\Enabled = 0` | 已套用 |
| 隱私權 → 診斷 → 個人化體驗 = 關閉 | `Privacy\TailoredExperiences… = 0` | 已套用 |
| 檔案總管 → 選項 → 開啟以「本機」 | `Advanced\LaunchTo = 1` | **未套用** |
| 檔案總管 → 進階 → 減少項目間的空白區域 | `Advanced\UseCompactMode = 1` | 已套用 |
| （新增）顯示副檔名 | `Advanced\HideFileExt = 0` | 已套用 |

有兩項在這個 build 上**根本不存在**（`TaskbarMn` 的 Chat 按鈕、`Start_TrackProgs`），
manifest 標為 `absent_ok` —— 「未設定」就是可接受的狀態，腳本不會去建立它們，
漂移檢查也不會報成問題。把預設值就對的東西報成 DRIFT，只會訓練你忽略整份報告。

### 診斷資料的老實話

`AllowTelemetry = 0` 在**專業版上不會真的生效**：Windows 11 專業版的診斷資料下限是
1（必要），只有企業版與教育版吃 0。manifest 把它標為 `informational`，
apply 腳本不會套用，驗證器也不會宣告一個它交付不了的成功。

## 檔案總管導覽窗格（.reg）

⚠️ 這兩支 `.reg` 寫入 **HKLM**：影響所有使用者、需要提權、沒有單一使用者的退出選項。

| 檔案 | 作用 |
|---|---|
| `remove-home-from-navigation-pane.reg` | 隱藏「常用」 |
| `restore-home-in-navigation-pane.reg` | 還原 |
| `remove-gallery-from-navigation-pane.reg` | 隱藏「媒體庫」 |
| `restore-gallery-in-navigation-pane.reg` | 還原 |

**原始的兩支沒有還原檔**，還原檔是本次補上的。

### 不對稱，如實記錄

兩支「移除」的結構**不一樣**，這來自它們的原始出處，此處照實記錄而非默默「修正」：

- **常用** 只寫一個機碼：`…\NameSpace\{f874310e-…}` → `HiddenByDefault = 1`
- **媒體庫** 除了同樣的機碼，還多寫 `…\Policies\NonEnum` → `"{e88865ea-…}" = 1`

所以媒體庫的還原檔多一行 `"{e88865ea-…}"=-`（`=-` 是刪除該值），常用的沒有。

### 效果不是永久的

`Explorer\Desktop\NameSpace` 的項目會被 Windows 功能更新重建。更新後「常用」或
「媒體庫」跑回來是預期行為，重新套用即可，不是檔案壞了。

### 編碼

四個檔都是 **UTF-16LE 含 BOM、CRLF**。`regedit` 會靜默拒絕掉了 BOM 的 `.reg`，
所以 `.gitattributes` 把 `*.reg` 標成 `-text`，讓 Git 完全不碰這些位元組。

## 留給手動的

| 項目 | 為什麼不自動化 |
|---|---|
| 鎖定畫面小工具 = 關閉 | policy 路徑在各 build 之間不穩定 |
| 開始 → 資料夾 = 設定、檔案總管 | `Explorer\VisiblePlaces` 是未公開的 REG_BINARY blob |
| 開始 → 更多釘選項目 | 版面狀態，非布林值 |
| 檔案總管 → 選項 → 清除隱私權紀錄 | 一次性動作，沒有可宣告的目標狀態 |

這幾項會出現在 `Test-AdeDrift.ps1` 的報告裡，標記 `MANUAL`。
