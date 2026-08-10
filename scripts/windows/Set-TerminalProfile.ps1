#Requires -Version 7.0
<#
.SYNOPSIS
    Merge assets/windows/terminal/settings.fragment.jsonc into the live
    Windows Terminal settings.json.

.DESCRIPTION
    Merges. Never replaces. The live file holds a machine-specific
    `defaultProfile` GUID and dynamically generated profile entries (WSL, Azure
    Cloud Shell) that cannot be reconstructed from source — overwriting it
    would cost you those.

    合併，不覆蓋。實檔含機器專屬的 defaultProfile GUID 與動態產生的設定檔
    （WSL、Azure Cloud Shell），那些無法從原始碼重建，整檔覆蓋就會弄丟。

    No elevation required. Backs the file up as
    settings.json.bak.yyyyMMdd-HHmmss before writing.

    Two things the original hand-written note got wrong, both fixed in the
    fragment rather than here:
      * initialCols / initialRows are ROOT-level, not profiles.defaults keys.
      * the font face is the family name "Sarasa Mono TC", not the file name
        "SarasaMonoTC" — a wrong face falls back to Cascadia with no error.

.EXAMPLE
    ./Set-TerminalProfile.ps1 -WhatIf
#>
[CmdletBinding(SupportsShouldProcess)]
param([switch]$Quiet)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..' 'lib' 'AdeCommon.psm1') -Force
$null = Test-AdeHost

$manifest = Get-AdeManifest -Name tweaks
$repoRoot = Get-AdeRepoRoot
$results  = [System.Collections.Generic.List[object]]::new()

$settingsPath = [Environment]::ExpandEnvironmentVariables($manifest.terminal.settings_path)
$fragmentPath = Join-Path $repoRoot $manifest.terminal.fragment

if (-not (Test-Path -LiteralPath $settingsPath)) {
    $results.Add((New-AdeResult -Category 'Terminal' -Item 'settings.json' -Declared 'present' -Actual $null `
        -Verdict 'UNMEASURED' -Detail "not found: $settingsPath — launch Windows Terminal once first"))
    exit ($results | Write-AdeReport -Quiet:$Quiet)
}

# Both files are JSONC. PowerShell 7's ConvertFrom-Json handles the comments.
$live     = Get-Content -LiteralPath $settingsPath -Raw -Encoding UTF8 | ConvertFrom-Json
$fragment = Get-Content -LiteralPath $fragmentPath -Raw -Encoding UTF8 | ConvertFrom-Json

# Report the checks against the file AS IT IS ON DISK. Merge-AdeJson mutates
# $live in place, so evaluating afterwards would describe the outcome we want
# rather than the state we found — and under -WhatIf that is simply a lie.
foreach ($c in $manifest.terminal.checks) {
    $actual = Get-AdeJsonPathValue -Object $live -JsonPath $c.json_path
    $results.Add((New-AdeResult -Category 'Terminal' -Item $c.id -Declared $c.desired -Actual $actual `
        -Verdict $(if ("$actual" -eq "$($c.desired)") { 'OK' } else { 'DRIFT' }) -Detail $c.json_path))
}

$before = $live | ConvertTo-Json -Depth 20
$merged = Merge-AdeJson -Base $live -Fragment $fragment
$after  = $merged | ConvertTo-Json -Depth 20

if ($before -eq $after) {
    $results.Add((New-AdeResult -Category 'Terminal' -Item 'settings.json' -Declared 'merged' -Actual 'already merged' -Verdict 'OK'))
} elseif ($PSCmdlet.ShouldProcess($settingsPath, 'merge terminal fragment')) {
    $backup = Backup-AdeFile -Path $settingsPath
    # Terminal rewrites this file itself; UTF-8 without BOM is what it expects.
    [System.IO.File]::WriteAllText($settingsPath, $after, (New-Object System.Text.UTF8Encoding($false)))
    $results.Add((New-AdeResult -Category 'Terminal' -Item 'settings.json' -Declared 'merged' -Actual 'merged' `
        -Verdict 'OK' -Detail "backup: $backup"))
    Write-Warning 'Windows Terminal reloads settings.json on save; open tabs keep their old size until reopened.'
} else {
    $results.Add((New-AdeResult -Category 'Terminal' -Item 'settings.json' -Declared 'merged' -Actual 'unmerged' `
        -Verdict 'DRIFT' -Detail 'would merge'))
}

# The font has to exist or the face name silently falls back to Cascadia.
Add-Type -AssemblyName PresentationCore -ErrorAction SilentlyContinue
$family = $manifest.terminal.checks | Where-Object id -eq 'terminal-font-face' | Select-Object -First 1
if ($family) {
    $found = try { [Windows.Media.Fonts]::SystemFontFamilies | Where-Object Source -eq $family.desired } catch { $null }
    $results.Add((New-AdeResult -Category 'Terminal' -Item 'font family present' -Declared $family.desired `
        -Actual $(if ($found) { 'installed' } else { $null }) `
        -Verdict $(if ($found) { 'OK' } else { 'DRIFT' }) `
        -Detail 'a face name that does not resolve falls back to Cascadia with no error'))
}

exit ($results | Write-AdeReport -Quiet:$Quiet)
