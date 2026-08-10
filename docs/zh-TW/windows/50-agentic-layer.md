# 50 — Agentic 層

[English](../../en/windows/50-agentic-layer.md) ·
[← 軟體](40-software.md) · [總覽 →](00-overview.md)

這是整台機器最有價值、也最不明顯的部分：**一份 `AGENTS.md`，被六個工具用五種不同機制取用。**
原始的 `軟體配置.txt` 完全沒提到它 —— 重灌一次就會消失，而且沒有任何安裝程式會幫你重建。

完整說明在 [`templates/agentic/README.md`](../../../templates/agentic/README.md)，
本頁只講怎麼做與為什麼。

```powershell
./scripts/windows/Install-AgenticLayer.ps1 -WhatIf
./scripts/windows/Install-AgenticLayer.ps1
```

冪等：**連跑兩次，第二次必須零變更。** 這就是這支腳本的驗收標準。

## 扇出

| 目標 | 機制 |
|---|---|
| `~/.claude/CLAUDE.md` | `@~/…/AGENTS.md` import（相對路徑可用） |
| `~/.codex/AGENTS.md` | **NTFS symlink** |
| `~/.copilot/copilot-instructions.md` | **NTFS symlink** |
| `~/.gemini/GEMINI.md` | `@` import，**必須絕對路徑** |
| `~/.config/opencode/opencode.json` | `"instructions": [ … ]` |

契約本體住在 `$env:OneDrive\_sy5tem-agentic\AGENTS.md`。那是一個獨立的、
**沒有 remote** 的本機 git repo，本倉庫只**引用**它，不收它的內容。
沒有 remote 是刻意的，不是待辦事項。

## symlink 的問題

建立 NTFS symlink 需要**開發人員模式或提權**。實機的開發人員模式是**關的**
（`HKLM:\…\AppModelUnlock\AllowDevelopmentWithoutDevLicense` 不存在），
所以那兩條 symlink 當初是在提權 shell 裡建的。

腳本會偵測，並依序降級：

1. 已經是指向正確目標的 symlink → 不動（`OK`）
2. 開發人員模式開著、或目前提權 → 建 symlink
3. 否則 → 同磁碟區 hardlink，**並警告**
4. 否則 → 純複製，標記 `Degraded`

hardlink 能用，但 OneDrive 同步時若把檔案換掉就會斷，而且與「檔案随選」的預留位置
互動不良 —— 它是退路，不是等價選項。要真正的 symlink：
設定 → 系統 → 開發人員專用 → 開發人員模式，或用提權 shell 重跑。

腳本刪除舊連結時用的是連結物件本身的 `.Delete()`，不是 `Remove-Item -Recurse` ——
對目錄連結遞迴刪除有可能刪掉**目標**的內容。

## 哪些進版控、哪些只記錄

**進版控（已去識別）**：`claude/settings.json`（實測無機密、無使用者路徑，原樣可用）、
`codex/config.toml.template`（**只有手寫子集**）、`gemini/GEMINI.md.template`、
`opencode/opencode.json.template`、`AGENTS.example.md`（快照）。

**只記錄，絕不入庫**：所有憑證檔（清單在 `templates/agentic/README.md`）、
Herdr 裝進四個工具的 hook 腳本（重裝即覆蓋）、cc-switch 的 skill 同步機制與它的資料庫
（含 API 金鑰）。

`.codex/config.toml` 為什麼只取子集：實檔約有一半是 Codex 自己產生的 —— runtime 執行檔
路徑、named pipe GUID、可信客戶端 SHA256 白名單、逐專案 trust、hook 雜湊 pin。
那些每次 runtime 更新都會變、且能識別特定機器；複製到別台機器只會弄壞 Codex。

## 快照會腐化，而且是刻意讓它看得見

`templates/agentic/AGENTS.example.md` 是**快照，不是同步來源**。它與正典 `AGENTS.md`
逐位元相同（以 2026-08-11 為準），之後一定會偏離。

`Test-AdeDrift.ps1` 比對兩者的 SHA256，偏離時報 `INFO`。**不做自動同步器** ——
那會變成第三個真相來源。讓腐化被看見，比讓它安靜地發生好。

## cc-switch 與 Herdr：不要跟它們搶

**cc-switch** 是 agentic 層的實質協調者：開機自動啟動、跨八個 app 切換供應商，
並用 `skillStorageLocation: "cc_switch"` + `skillSyncMethod: "auto"` 把正典 skill store
扇出到 `.claude/skills`、`.codex/skills`、`.grok/skills`、`.cursor/skills-cursor`。
自己再寫一套同步只會跟它打架。在 GUI 裡設好那兩個選項就好。

**Herdr** 會把幾乎相同的 hook 腳本裝進四個工具，而且**重裝就覆蓋**。
所以順序是：先跑 `Install-AgenticLayer.ps1`，**再**裝 Herdr。

### 已知孤兒 ⚠️

`~/.codex/skills/writing-for-agents` **只**存在於 Codex 側，不在正典 store。
重灌時只還原 store 就會弄丟它。請明確裁決 —— 收進 store，或接受它是 Codex 本機的 ——
而不是重灌後才發現不見了。

## 既有缺陷（非本次引入）

兩個在整理過程中發現、本次**不修**、但必須記下來的問題，免得將來重建時把 bug 一起忠實重建：

- `~/.claude/hooks/herdr-agent-state.ps1` 存在，但 `~/.claude/settings.json` 沒有 `hooks`
  區塊 —— 不像 Codex 用 `hooks.json` 加雜湊 pin 接上去，**Claude 這一份從來沒被呼叫過**。
- `~/.config/opencode/opencode.json` 釘住一個舊的 Codex runtime 雜湊，很可能指向一條
  已經被刪掉的路徑。
