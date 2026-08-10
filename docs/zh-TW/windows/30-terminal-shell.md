# 30 — 終端機與 Shell

[English](../../en/windows/30-terminal-shell.md) ·
[← 桌面與檔案總管](20-desktop-explorer.md) · [下一步：軟體 →](40-software.md)

## Windows Terminal

```powershell
./scripts/windows/Set-TerminalProfile.ps1 -WhatIf
./scripts/windows/Set-TerminalProfile.ps1
```

腳本把 `assets/windows/terminal/settings.fragment.jsonc` **合併**進實檔，不覆蓋。
實檔含機器專屬的 `defaultProfile` GUID 與動態產生的設定檔（WSL、Azure Cloud Shell），
那些無法從原始碼重建 —— 整檔覆蓋就會弄丟它們。合併前會備份成
`settings.json.bak.yyyyMMdd-HHmmss`。

### 原始筆記為什麼從來沒生效 ⚠️

原始筆記寫「100x24 / 預設值→外觀→字體＝SarasaMonoTC」。實機的 `profiles.defaults`
是空物件 `{}` —— **這兩項從來沒有真的落到設定檔裡**。有兩個獨立的原因：

**一、`initialCols` 和 `initialRows` 在根層級**，不是 `profiles.defaults` 底下的鍵。
放錯層級不會報錯，只是不生效。

**二、字型 face 值必須是家族名 `Sarasa Mono TC`（三段有空格），不是檔名 `SarasaMonoTC`。**
填錯不會有錯誤訊息、不會有警告，只會靜默退回 Cascadia Mono。

正確的形狀：

```jsonc
{
  "initialCols": 100,
  "initialRows": 24,
  "profiles": { "defaults": { "font": { "face": "Sarasa Mono TC", "size": 12 } } }
}
```

在任何機器上確認家族名：

```powershell
Add-Type -AssemblyName PresentationCore
[Windows.Media.Fonts]::SystemFontFamilies | Where-Object Source -like '*Sarasa*'
```

字型取得方式見 `assets/windows/fonts/README.md`（winget 沒有這個套件）。

### 以系統管理員執行此設定檔

原始筆記的「PowerShell → 以系統管理員執行此設定檔＝開啟」對應 PowerShell Core 設定檔上的
`"elevate": true`，實機**已經設好**。這一項不放進 fragment，因為設定檔的 GUID 是機器專屬的。

值得知道自己選了什麼：預設設定檔是提權的，代表**每一個新分頁都是系統管理員**。
這也是為什麼本倉庫的腳本自己做提權檢查、而不是假設沒有權限。

## PowerShell

所有腳本都要求 **PowerShell 7 以上**（`#Requires -Version 7.0`）。Windows PowerShell 5.1
不夠：JSONC 解析、`Get-Item` 的 `LinkType`／`Target`、以及本倉庫用到的幾個運算子都需要 7。

實機**沒有任何 PowerShell 設定檔**（`$PROFILE` 的兩個版本都不存在），
`.gitconfig` 只有兩行、沒有身分設定，也沒有 `~/.ssh/config`。Shell 層是一片空白 ——
這是刻意記錄下來的現況，不是遺漏。

## 執行原則 ⚠️ 這裡刻意不照原文

原始筆記寫的是：

```powershell
Set-ExecutionPolicy Unrestricted
```

**本倉庫建議改成：**

```powershell
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser
```

理由，寫清楚讓你自己決定：

- `RemoteSigned` 擋掉**帶有網路標記（Mark-of-the-Web）的未簽署腳本** —— 也就是任何以
  下載檔、ZIP、郵件附件形式進來的東西 —— 同時讓你自己寫的本機腳本照跑。
- `Unrestricted` 只會**提示**，然後照樣執行那些檔案。對一個公開倉庫來說，
  「下載 ZIP 然後執行腳本」正是要防的路徑。
- **`git clone` 不會設定網路標記**，所以 `RemoteSigned` 對這個倉庫的正常用法零摩擦。
  如果你是下載 ZIP，用 `Get-ChildItem -Recurse | Unblock-File` 明確解除封鎖 —— 一個
  刻意的動作，而不是預設就放行。
- `-Scope CurrentUser` 不動 LocalMachine 原則，不影響其他帳號與服務。

同時也要誠實：**執行原則不是安全邊界**，Microsoft 自己就是這樣說的。繞過它的方法很多。
它擋的是意外，不是攻擊者。

如果你仍然要 `Unrestricted`，那是你的機器 —— 只是它留在這裡當一條有風險註記的手動步驟，
不會變成腳本的預設值。

## WSL

實機有一個 WSL2 發行版：`Ubuntu`（目前停止）。

```powershell
wsl -l -v
```

Linux 那一邊還沒寫，見 [linux/README.md](../linux/README.md)。
