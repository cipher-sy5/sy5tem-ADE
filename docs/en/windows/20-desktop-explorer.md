# 20 — Desktop, taskbar and File Explorer

[繁體中文](../../zh-TW/windows/20-desktop-explorer.md) ·
[← OS baseline](10-os-baseline.md) · [Next: terminal & shell →](30-terminal-shell.md)

Roughly two thirds of the Settings-app work has a machine-readable registry
equivalent, declared in `manifest/tweaks.windows.jsonc`. The rest is in the
manual section at the bottom of this page.

```powershell
./scripts/windows/Set-SystemTweaks.ps1 -WhatIf          # look first
./scripts/windows/Set-SystemTweaks.ps1 -Scope User      # no elevation
./scripts/windows/Set-SystemTweaks.ps1 -Scope Machine   # elevated
```

Shell tweaks need an explorer.exe restart before they show up. The script will
**not** do that for you by default — killing your shell without warning is
hostile. Pass `-RestartExplorer` when you want it.

## Automated

| Settings-app location | Value | State on this machine |
|---|---|---|
| 個人化 → 色彩 → 標題列與視窗框線輔色 (accent on title bars) | `DWM\ColorPrevalence = 1` | applied |
| 個人化 → 工作列 → 搜尋 = 隱藏 (hide search) | `Search\SearchboxTaskbarMode = 0` | applied |
| 個人化 → 工作列 → 工作檢視 = 關閉 (hide Task view) | `Advanced\ShowTaskViewButton = 0` | applied |
| 個人化 → 工作列 → 小工具 = 關閉 (hide Widgets) | `Advanced\TaskbarDa = 0` | applied |
| 個人化 → 開始 → 建議項目 = 關閉 (no recommendations) | `Advanced\Start_IrisRecommendations = 0` | applied |
| 個人化 → 開始 → 最近開啟的項目 = 關閉 (no recent docs) | `Advanced\Start_TrackDocs = 0` | applied |
| 隱私權 → 一般 → 廣告 ID = 關閉 (no advertising ID) | `AdvertisingInfo\Enabled = 0` | applied |
| 隱私權 → 診斷 → 個人化體驗 = 關閉 | `Privacy\TailoredExperiences… = 0` | applied |
| 檔案總管 → 選項 → 開啟以「本機」 (open to This PC) | `Advanced\LaunchTo = 1` | **not applied** |
| 檔案總管 → 進階 → 減少項目間的空白區域 (compact view) | `Advanced\UseCompactMode = 1` | applied |
| (added) show file extensions | `Advanced\HideFileExt = 0` | applied |

Two of these do not exist at all on this build (`TaskbarMn`, the old Chat
button, and `Start_TrackProgs`). The manifest marks them `absent_ok` — "not set"
is an acceptable state, the apply script leaves them alone, and the drift check
does not flag them. Reporting a correct default as DRIFT only teaches you to
ignore the whole report.

### An honest note about diagnostic data

`AllowTelemetry = 0` **does not do what it says on Pro**: Windows 11 Pro floors
diagnostic data at 1 (Required/Basic); only Enterprise and Education honour 0.
The manifest marks it `informational`, the apply script skips it, and the
checker never claims a success it cannot deliver.

## File Explorer navigation pane (.reg)

⚠️ Both of these write to **HKLM**: every user on the machine, elevation
required, no per-user opt-out.

| File | Effect |
|---|---|
| `remove-home-from-navigation-pane.reg` | hides 常用 (Home) |
| `restore-home-in-navigation-pane.reg` | undo |
| `remove-gallery-from-navigation-pane.reg` | hides 媒體庫 (Gallery) |
| `restore-gallery-in-navigation-pane.reg` | undo |

**The two originals had no undo files.** The restores were written for this
repository.

### An asymmetry, recorded rather than fixed

The two "remove" files are **not** structurally the same. This comes from where
they originated, and it is recorded rather than silently corrected:

- **Home** writes one key: `…\NameSpace\{f874310e-…}` → `HiddenByDefault = 1`
- **Gallery** writes that key *and* `…\Policies\NonEnum` → `"{e88865ea-…}" = 1`

So the Gallery undo carries an extra `"{e88865ea-…}"=-` line (`=-` deletes a
value) and the Home undo does not.

### The effect is not permanent

`Explorer\Desktop\NameSpace` entries are rebuilt by Windows feature updates. If
Home or Gallery comes back after an update, re-apply — that is expected, not a
broken file.

### Encoding

All four are **UTF-16LE with a BOM and CRLF**. `regedit` silently rejects a
`.reg` file that lost its BOM, which is why `.gitattributes` marks `*.reg` as
`-text` so Git never touches the bytes.

## Left manual

| Item | Why not automated |
|---|---|
| 鎖定畫面小工具 = 關閉 (lock-screen widgets) | the policy path is unstable across builds |
| 開始 → 資料夾 (Start menu folders) | `Explorer\VisiblePlaces` is an undocumented REG_BINARY blob |
| 開始 → 更多釘選項目 (more pins) | a layout state, not a boolean |
| 檔案總管 → 選項 → clear privacy history | a one-off action with no declarable target state |

These appear in the `Test-AdeDrift.ps1` report marked `MANUAL`.
