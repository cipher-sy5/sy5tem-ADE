# Office 365 (Office Deployment Tool)

**The ODT binary (`setup.exe`) is deliberately not in this repository.**
It is Microsoft's, redistribution is not ours to grant, it is refreshed roughly
monthly, and a 7.3 MB unexplained executable in a public "run these scripts"
repo is exactly the shape of a supply-chain attack. Fetch it instead.

**本倉庫刻意不收 ODT 的 `setup.exe`。** 它屬於 Microsoft、重散布未經授權、
每月更新（放進版控第一天就是過期品），而且公開倉裡一顆來歷不明的 7.3 MB
執行檔本身就是供應鏈攻擊的形狀。請改用下列方式取得。

## Get the tool / 取得工具

```powershell
winget install --exact --id Microsoft.OfficeDeploymentTool `
  --accept-package-agreements --accept-source-agreements --silent
```

Fallback: Microsoft Download Center, "Office Deployment Tool"
(<https://www.microsoft.com/download/details.aspx?id=49117>) — a self-extracting
installer; run it with `/extract:<dir> /quiet`.

The copy this repository was written against was version `16.0.19328.20210`,
SHA256 `CD2438B08DE9FCFB012F39D9178668FABC93F43C4A0AB02BF28AEB8BF44E3A47`.
That is recorded for traceability only; use a current build.

## Choose the right configuration / 選對設定檔 ⚠️

There are two, and they are not interchangeable:

| File | Product ID | For |
|---|---|---|
| `configuration-o365-proplus.xml` | `O365ProPlusRetail` | Microsoft 365 Apps for enterprise |
| `configuration-o365-home.xml` | `O365HomePremRetail` | Microsoft 365 Personal / Family |

Check what the machine actually has **before** running anything:

```powershell
(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration').ProductReleaseIds
```

Why this matters here: the original `setting.xml` targeted `O365ProPlusRetail`,
but the machine this repository documents has **`O365HomePremRetail - zh-tw`**
installed. Both configurations carry `<RemoveMSI/>`, so running the mismatched
one is not a harmless no-op.

原始的 `setting.xml` 指定 `O365ProPlusRetail`，但實機裝的是
**`O365HomePremRetail - zh-tw`**。兩份設定都帶 `<RemoveMSI/>`，
跑錯那一份不是「沒事發生」。

## Run / 執行

From an **elevated** PowerShell, in the directory the ODT extracted to:

```powershell
.\setup.exe /configure <path-to>\configuration-o365-home.xml
```

Elevation is required because ODT writes to `%ProgramFiles%` and to HKLM.

## What was changed from the original / 與原始檔的差異

`setting.xml` carried `Configuration ID="c9419733-…"`. That attribute is an
optional deployment identifier emitted by the Office Customization Tool, not a
setting; it has been removed so nothing unique to one deployment is published.
