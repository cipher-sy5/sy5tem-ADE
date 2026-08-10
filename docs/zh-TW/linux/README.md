# Linux（尚未建成）

[English](../../en/linux/README.md)

**現況：這裡只有形狀，沒有內容。** 不要把本頁讀成「已經支援 Linux」。

## 已經在的東西

機器上有一個 WSL2 發行版 `Ubuntu`（目前停止）。它由 Store／MSIX 版的 `Microsoft.WSL`
提供，只需要 `VirtualMachinePlatform` 選用功能 —— 詳見
[windows/10-os-baseline.md](../windows/10-os-baseline.md)。

所以 Linux 這一段有現成的測試目標，不必先架任何東西。

## 加進來時會長什麼樣

目錄結構是 platform-first，就是為了讓這件事變成**新增**而不是**重整**：

- `docs/en/linux/` 與 `docs/zh-TW/linux/` —— 已存在，補內容即可
- `manifest/*.linux.jsonc` —— 與 Windows 版同構的宣告檔
- `scripts/linux/*.sh` —— 與 Windows 對應腳本同名同義

腳本用 bash 而不是 pwsh。pwsh 確實能跑在 Linux 上，但一台全新的 Ubuntu／WSL 只有 bash ——
「到處都用 pwsh」等於讓 bootstrap 依賴一個還沒裝的東西，順序上轉不過來。

## 三件現在就知道的事

**一、共用宣告，不共用機制。** manifest 可以共用（同一個工具在 Windows 是 winget id、
在 Linux 是 apt 套件名）；registry、powercfg、DISM、winget、Windows Terminal、
檔案總管這些完全不共用。明確標「N/A」比默默省略好。

**二、CLI 契約要一致。** Linux 腳本接受 `--dry-run`（等同 `-WhatIf`）、`--json`，
離開碼一樣是 0 乾淨／1 有漂移／2 無法執行／3 有未量測項。

**三、Windows 腳本不准寫進 `\\wsl$\...`。** 權限與 metadata 會被弄壞。跨界只走一條路：
一支 `Invoke-WslBootstrap.ps1`，內容就是 `wsl.exe -d Ubuntu -- bash -lc '…/bootstrap.sh'`。

## agentic 層大致可以直接搬

AGENTS.md 的扇出機制在 Linux 上幾乎一樣：`.claude/CLAUDE.md` 的 import、
`.codex/AGENTS.md` 的連結、`opencode.json` 的 `instructions` 陣列都同構，
差別只在連結原語 —— `ln -s` 不需要開發人員模式，Windows 那一整套降級邏輯在這裡是多餘的。

要注意的是 `.claude/settings.json` 的 `statusLine` 指令：它目前呼叫
`/c/Program Files/nodejs/node`，那是 Git Bash 風格的路徑，跨平台時需要分支處理。
