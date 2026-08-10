# 40 — 軟體

[English](../../en/windows/40-software.md) ·
[← 終端機與 Shell](30-terminal-shell.md) · [下一步：Agentic 層 →](50-agentic-layer.md)

真相來源是 [`manifest/packages.windows.jsonc`](../../../manifest/packages.windows.jsonc)。
本頁只解釋它為什麼長那樣，以及沒被它涵蓋的東西。

```powershell
./scripts/windows/Install-Packages.ps1 -WhatIf                     # 只看必要項
./scripts/windows/Install-Packages.ps1 -State required,optional
```

## `state` 欄位是重點

前身 `軟體配置.txt` 只能表達「要裝」。結果是 VLC、NanaZip、Cursor、Chocolatey、
Docker、三家 VPN、AnyDesk、VcXsrv、Snipaste、GitHub Desktop **十幾個從未安裝的套件，
在文件裡假裝了好幾個月的現況**。反過來，實機上約有二十個套件文件完全沒寫。

所以 manifest 的每一條都有狀態：

| state | 意義 | 缺席算不算漂移 |
|---|---|---|
| `required` | 必須安裝 | 算（`MISSING`） |
| `optional` | 視場景 | 不算 |
| `planned` | 想裝，還沒裝 | 不算 |
| `evaluated-out` | 評估過、決定不裝 | **存在才算**（`CONTRADICTION`） |
| `unresolved` | 識別碼本身有問題 | 只回報 |

**不再用某個套件時，改它的 `state` 並補 `reason`，不要刪那一行。** 這就是讓清單
「一直在變」變便宜、又不弄丟決策歷史的辦法。

## 幾條值得單獨說的

**四支 agent CLI 是 npm 全域套件，不是 winget。** `@anthropic-ai/claude-code`、
`@openai/codex`、`@google/gemini-cli`、`opencode-ai`。原始筆記寫
`winget install Anthropic.ClaudeCode` —— 那個套件確實存在，但實機不是那樣裝的。

**Python 3.12 vs 3.14。** 原始筆記要 3.14，實機是 3.12.10。manifest 照實記 3.12 為
`required`，並把 3.14 留成 `planned`。升級是獨立裁決，不是改文件就算數。

**兩個 Microsoft Store ID 原本沒有名字。** 已查明：`9NT1R1C2HH7J` = ChatGPT（OpenAI）；
`XP8JNQFBQH6PVF` = Perplexity AI —— 但後者 **winget 的 msstore 索引查無此套件**
（`winget show` 找不到、DisplayCatalog API 回 404），所以標為 `unresolved`：
只能從 Store app 安裝，或者把它從清單刪掉。

**原始筆記那兩行的 `–silent` 是全形連字號（U+2013），不是 `--silent`。**
那個旗標從來沒生效過。現在旗標由腳本產生、不再逐行手打，這類錯誤結構上不可能再發生；
CI 另外有一條 lint 擋住全形連字號回流。

**Tailscale 已安裝但原文件沒寫**，而原文件列的三家消費級 VPN 一個都沒裝。實際在做這件事的是它。

## 字型：Sarasa Mono TC

**winget 沒有這個套件。** 從 <https://github.com/be5invis/Sarasa-Gothic/releases> 下載，
至少安裝 `SarasaMonoTC-Regular.ttf`。授權是 SIL OFL 1.1；本倉庫不重散布字型檔
（`*.ttf` 已被 gitignore）。

實機是 **per-user 安裝**，檔案在 `%LOCALAPPDATA%\Microsoft\Windows\Fonts`，
HKLM 的 Fonts 機碼查不到 —— 所以漂移檢查兩個位置都看，只查機器範圍會得到假陰性。

⚠️ 要填進 Windows Terminal 的是家族名 **`Sarasa Mono TC`**（有空格），不是檔名。
見 [30](30-terminal-shell.md)。

## Visual C++ Build Tools

原始筆記寫「使用 C++ 的桌面開發 前三項」。**這無法重現** —— 沒有人知道是哪三項，
而且 VS 安裝程式的清單順序會變。改成明確指令：

```powershell
winget install --exact --id Microsoft.VisualStudio.2022.BuildTools `
  --accept-package-agreements --accept-source-agreements `
  --override "--quiet --wait --norestart --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended"
```

manifest 裡是 `planned`，`install_override` 欄位就是上面那串。
pip 要編譯 C 擴充時才需要它。

注意它與已安裝的 `BrechtSanders.WinLibs.POSIX.UCRT`（GCC）功能重疊 —— 該刻意擇一，
而不是兩個都留著碰運氣。

## Office 365 ⚠️ 本倉庫裡最危險的動作

完整說明在 [`assets/windows/office/README.md`](../../../assets/windows/office/README.md)。三個重點：

1. **`setup.exe` 不在倉庫裡。** 用
   `winget install --exact --id Microsoft.OfficeDeploymentTool` 取得。
2. **有兩份設定檔，不能互換。** 原始的 `setting.xml` 指定 `O365ProPlusRetail`，
   實機裝的是 `O365HomePremRetail - zh-tw`。
3. **兩份都帶 `<RemoveMSI/>`。** 跑錯那一份不是「沒事發生」。

執行前先確認：

```powershell
(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration').ProductReleaseIds
```

`Test-AdeDrift.ps1` 會檢查這一項，但**絕不會**自己去跑 `/configure`。

## Firefox

兩個 `about:config` 項目（`browser.translations.enable`、
`browser.translations.automaticallyPopup`）有可重現的載體：把
`assets/windows/firefox/user.js` 複製到

```
%APPDATA%\Mozilla\Firefox\Profiles\<hash>.default-release\user.js
```

**複製時 Firefox 必須是關閉的。** 手動走 `about:config` 是等價路徑，
腳本不自動做這件事（要先找到正確的 profile 目錄，而且要先關掉瀏覽器）。
