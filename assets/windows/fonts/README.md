# Fonts

Only one font is part of this environment: **Sarasa Mono TC**, the Traditional
Chinese monospace member of the Sarasa Gothic family. It is the terminal and
editor face, chosen because CJK glyphs are exactly two columns wide against the
Latin glyphs — which is what makes box drawing and aligned tables survive in a
terminal.

本環境只用一款字型：**Sarasa Mono TC**（更紗黑體 等寬 繁體中文）。
選它的理由是 CJK 字寬正好是拉丁字寬的兩倍，終端機裡的表格與框線才不會錯位。

## Not available via winget / winget 沒有這個套件

Checked: there is no Sarasa package in the winget index. Download it from the
upstream releases page:

<https://github.com/be5invis/Sarasa-Gothic/releases>

Take the `SarasaMonoTC-TTF-<version>.zip` (or the super-TTC bundle) and install
the `SarasaMonoTC-Regular.ttf` at minimum. Bold/Italic are optional.

## Two install locations, and it matters / 兩個安裝位置，差別是實質的

| Install as | Lands in | Registry | Visible to |
|---|---|---|---|
| Current user (right-click → 安裝) | `%LOCALAPPDATA%\Microsoft\Windows\Fonts` | `HKCU:\…\Windows NT\CurrentVersion\Fonts` | that user only |
| All users (right-click → 為所有使用者安裝) | `%WINDIR%\Fonts` | `HKLM:\…\Windows NT\CurrentVersion\Fonts` | everyone, needs elevation |

On the machine this repository documents the font is installed **per-user**, so
`%WINDIR%\Fonts` and the HKLM key show nothing. Any drift check must look in
both places or it will report a false negative.

## The name to actually use / 真正要填的名字 ⚠️

The **font family name is `Sarasa Mono TC`** — three words with spaces. The file
is called `SarasaMonoTC-Regular.ttf`, and that file name is **not** a valid font
face value. Putting `SarasaMonoTC` into Windows Terminal produces no error and
no warning; it silently falls back to Cascadia Mono. This is the reason the
original setup note's terminal font never took effect.

Verify the family name on any machine:

```powershell
Add-Type -AssemblyName PresentationCore
[Windows.Media.Fonts]::SystemFontFamilies | Where-Object Source -like '*Sarasa*'
```

## Licence

Sarasa Gothic is released under the **SIL Open Font License 1.1**. This
repository does not redistribute the font files (`*.ttf` / `*.otf` are
git-ignored); it only records where to get them.
