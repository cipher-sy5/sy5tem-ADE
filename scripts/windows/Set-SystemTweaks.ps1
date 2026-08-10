#Requires -Version 7.0
<#
.SYNOPSIS
    Apply the registry and power settings declared in manifest/tweaks.windows.jsonc.

.DESCRIPTION
    Split by scope, not by script. `-Scope User` (HKCU + powercfg) needs no
    elevation; `-Scope Machine` (HKLM) does. The default runs the user half and
    reports the machine half as needing elevation, rather than dying halfway.

    依範圍切分，不是依腳本切分。User 範圍不需提權，Machine 範圍需要；
    預設會做完 User 那半，並把 Machine 那半標為「需提權」，而不是跑到一半就死。

    Before any registry write, the whole key is exported to
    _backup/<timestamp>/ and the prior value is recorded. At the end an
    Undo-<timestamp>.reg is generated from the change records — including
    `"Name"=-` lines for values that did not exist before, which `reg export`
    alone cannot express.

    每次寫入前先把整個機碼匯出到 _backup/<timestamp>/，並記下舊值；
    結束時由變更紀錄產生 Undo-<timestamp>.reg，含 reg export 表達不了的
    「這個值本來不存在」。

.PARAMETER RestartExplorer
    Restart explorer.exe so the shell tweaks take effect immediately. Off by
    default — silently killing the shell mid-run is hostile.

.EXAMPLE
    ./Set-SystemTweaks.ps1 -WhatIf
.EXAMPLE
    ./Set-SystemTweaks.ps1 -Scope User
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [ValidateSet('User', 'Machine', 'All')][string]$Scope = 'All',
    [switch]$SkipPower,
    [switch]$RestartExplorer,
    [switch]$Quiet
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..' 'lib' 'AdeCommon.psm1') -Force
$null = Test-AdeHost

$manifest  = Get-AdeManifest -Name tweaks
$repoRoot  = Get-AdeRepoRoot
$stamp     = Get-Date -Format 'yyyyMMdd-HHmmss'
$backupDir = Join-Path $repoRoot "_backup/$stamp"
$elevated  = Test-AdeElevated
$results   = [System.Collections.Generic.List[object]]::new()
$undo      = [System.Collections.Generic.List[string]]::new()

$wantUser    = $Scope -in 'User', 'All'
$wantMachine = $Scope -in 'Machine', 'All'

if ($wantMachine -and -not $elevated -and -not $WhatIfPreference) {
    [void](Assert-AdeElevated -ForWhat 'Machine-scope (HKLM) tweaks')
}

foreach ($t in $manifest.registry) {
    $informational = ($t.PSObject.Properties['informational']) -and $t.informational
    if ($informational) {
        $results.Add((New-AdeResult -Category "Registry/$($t.scope)" -Item $t.id -Declared $t.desired `
            -Actual (Get-AdeRegistryValue -Path $t.path -Name $t.name) -Verdict 'INFO' -Detail 'declared informational; not applied'))
        continue
    }
    if ($t.scope -eq 'user'    -and -not $wantUser)    { continue }
    if ($t.scope -eq 'machine' -and -not $wantMachine) { continue }
    if ($t.scope -eq 'machine' -and -not $elevated) {
        $results.Add((New-AdeResult -Category 'Registry/machine' -Item $t.id -Declared $t.desired `
            -Actual (Get-AdeRegistryValue -Path $t.path -Name $t.name) -Verdict 'DRIFT' -Detail 'needs elevation'))
        continue
    }

    $before = Get-AdeRegistryValue -Path $t.path -Name $t.name

    # `absent_ok` means the Windows default already matches the intent. Writing
    # the value anyway would work, but it adds registry entries that carry no
    # information — and it would make this script and the drift checker
    # disagree about the same row, which is worse than either answer.
    if ($null -eq $before -and ($t.PSObject.Properties['absent_ok']) -and $t.absent_ok) {
        $results.Add((New-AdeResult -Category "Registry/$($t.scope)" -Item $t.id -Declared $t.desired -Actual $null `
            -Verdict 'OK' -Detail 'absent is acceptable; default already matches'))
        continue
    }

    # -WhatIf:$WhatIfPreference is NOT optional here. Set-AdeRegistryValue is a
    # module function and cannot see this script's $WhatIfPreference on its own;
    # without this it writes for real during a dry run. See AdeCommon.psm1.
    $r = Set-AdeRegistryValue -Path $t.path -Name $t.name -Value $t.desired -Type $t.type `
                              -BackupDir $backupDir -Category "Registry/$($t.scope)" `
                              -WhatIf:$WhatIfPreference
    $r.Item = $t.id
    $results.Add($r)

    if ($r.Verdict -eq 'DRIFT') {
        $hive = $t.path -replace '^HKLM:', 'HKEY_LOCAL_MACHINE' -replace '^HKCU:', 'HKEY_CURRENT_USER'
        $undo.Add("[$hive]")
        if ($null -eq $before) { $undo.Add("`"$($t.name)`"=-") }
        else { $undo.Add(('"{0}"=dword:{1:x8}' -f $t.name, [int]$before)) }
        $undo.Add('')
    }
}

# ── Power ───────────────────────────────────────────────────────────────────
if (-not $SkipPower -and $wantUser) {
    foreach ($p in $manifest.power.settings) {
        if (($p.PSObject.Properties['verify_before_use']) -and $p.verify_before_use) {
            $results.Add((New-AdeResult -Category 'Power' -Item $p.id -Declared $p.desired -Actual $null `
                -Verdict 'MANUAL' -Detail "alias unverified on this build: $($p.command)"))
            continue
        }
        # Read first, exactly the way Test-AdeDrift reads it. Reporting DRIFT on
        # a setting that is already correct — and then re-applying it — is how a
        # script stops being idempotent and starts being noise.
        $current = Get-AdePowerSettingMinutes -Subgroup $p.subgroup -Setting $p.setting
        if ($null -ne $current -and $current -eq $p.desired) {
            $results.Add((New-AdeResult -Category 'Power' -Item $p.id -Declared "$($p.desired) min" -Actual "$current min" -Verdict 'OK'))
            continue
        }
        $actualText = if ($null -eq $current) { $null } else { "$current min" }
        if ($PSCmdlet.ShouldProcess($p.id, $p.command)) {
            # Tokenise and invoke directly. Invoke-Expression on a string that
            # came out of a data file turns the manifest into a code-execution
            # surface, which is not what a manifest is for.
            $parts = @($p.command -split '\s+' | Where-Object { $_ })
            & $parts[0] @($parts[1..($parts.Count - 1)]) | Out-Null
            $results.Add((New-AdeResult -Category 'Power' -Item $p.id -Declared "$($p.desired) min" -Actual $actualText -Verdict 'OK' -Detail 'changed'))
        } else {
            $results.Add((New-AdeResult -Category 'Power' -Item $p.id -Declared "$($p.desired) min" -Actual $actualText `
                -Verdict 'DRIFT' -Detail "would run: $($p.command)"))
        }
    }
}

# ── Emit the undo file ──────────────────────────────────────────────────────
# UTF-16LE with a BOM and CRLF, or regedit silently refuses it.
if ($undo.Count -gt 0 -and -not $WhatIfPreference) {
    if (-not (Test-Path $backupDir)) { New-Item -ItemType Directory -Path $backupDir -Force | Out-Null }
    $undoPath = Join-Path $backupDir "Undo-$stamp.reg"
    $body = @('Windows Registry Editor Version 5.00', '') + $undo
    [System.IO.File]::WriteAllText($undoPath, (($body -join "`r`n") + "`r`n"),
        (New-Object System.Text.UnicodeEncoding($false, $true)))
    Write-Warning "Undo file written: $undoPath"
}

if ($RestartExplorer -and -not $WhatIfPreference) {
    if ($PSCmdlet.ShouldProcess('explorer.exe', 'restart so shell tweaks take effect')) {
        Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
    }
} elseif (@($results | Where-Object { $_.Category -like 'Registry*' -and $_.Detail -eq 'changed' }).Count) {
    Write-Warning 'Shell tweaks need an explorer.exe restart (or sign-out) to appear. Re-run with -RestartExplorer.'
}

exit ($results | Write-AdeReport -Quiet:$Quiet)
