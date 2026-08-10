#Requires -Version 7.0
<#
.SYNOPSIS
    Compare the declared state in manifest/*.jsonc against this machine.

.DESCRIPTION
    Read-only. Changes nothing, needs no elevation, and never repairs anything.

    唯讀。不改任何東西、不需提權、也絕不自動修復。

    The point of this script is that "what the notes say" and "what the machine
    has" always diverge. This turns that divergence into an exit code you can
    run once a month instead of a document nobody re-reads.

    Exit codes:
      0  no drift
      1  drift found (DRIFT / MISSING / CONTRADICTION)
      2  could not run (a manifest is missing or unparseable)
      3  ran, but something could not be measured — NOT a pass

.PARAMETER AgenticRoot
    Directory holding the canonical AGENTS.md that the agent CLIs fan out from.
    Defaults to $env:OneDrive\_sy5tem-agentic. Nothing machine-specific is
    hard-coded here; if it cannot be resolved, the agentic checks report
    UNMEASURED rather than failing.

.PARAMETER IncludeUndeclared
    Also list winget packages that are installed but absent from the manifest,
    so they can be promoted into it (or added to `ignore`).

.EXAMPLE
    ./Test-AdeDrift.ps1
.EXAMPLE
    ./Test-AdeDrift.ps1 -IncludeUndeclared -Format Json
#>
[CmdletBinding()]
param(
    [string]$AgenticRoot,
    [switch]$IncludeUndeclared,
    [ValidateSet('Table', 'Json')][string]$Format = 'Table',
    [switch]$Quiet
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..' 'lib' 'AdeCommon.psm1') -Force

try { $null = Test-AdeHost } catch { Write-Error $_; exit 2 }

$results = [System.Collections.Generic.List[object]]::new()
function Add-Result { param($r) if ($r -is [array]) { $r | ForEach-Object { $results.Add($_) } } else { $results.Add($r) } }

try {
    $mPackages = Get-AdeManifest -Name packages
    $mFeatures = Get-AdeManifest -Name features
    $mTweaks   = Get-AdeManifest -Name tweaks
} catch { Write-Error $_; exit 2 }

# ── Packages ────────────────────────────────────────────────────────────────
Write-Verbose 'Querying winget and npm...'
$wingetIds = Get-AdeInstalledWingetId
$npmIds    = Get-AdeInstalledNpmGlobal
$declared  = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)

foreach ($p in $mPackages.packages) {
    [void]$declared.Add($p.id)

    $present = switch ($p.source) {
        'winget'  { $wingetIds.Contains($p.id) }
        'msstore' { $wingetIds.Contains($p.id) }
        'npm'     { $npmIds.Contains($p.id) }
        default   { $null }   # 'manual' — no reliable probe
    }

    $verdict = if ($null -eq $present) {
        'MANUAL'
    } else {
        switch ($p.state) {
            'required'      { if ($present) { 'OK' } else { 'MISSING' } }
            'evaluated-out' { if ($present) { 'CONTRADICTION' } else { 'OK' } }
            'unresolved'    { 'INFO' }
            default         { 'OK' }   # optional / planned: absence is not drift
        }
    }

    $detail = "state=$($p.state)"
    if ($p.PSObject.Properties.Name -contains 'reason_en' -and $p.reason_en) { $detail += '; rejected' }

    Add-Result (New-AdeResult -Category "Package/$($p.source)" -Item $p.id `
        -Declared $p.state -Actual $(if ($null -eq $present) { $null } elseif ($present) { 'installed' } else { 'absent' }) `
        -Verdict $verdict -Detail $detail)
}

if ($IncludeUndeclared) {
    $ignoreRx = @($mPackages.ignore | ForEach-Object { '^' + [regex]::Escape($_).Replace('\*', '.*') + '$' })
    foreach ($id in $wingetIds) {
        if ($declared.Contains($id)) { continue }
        if ($ignoreRx | Where-Object { $id -match $_ }) { continue }
        Add-Result (New-AdeResult -Category 'Package/winget' -Item $id -Declared $null -Actual 'installed' `
            -Verdict 'UNDECLARED' -Detail 'installed but not in the manifest — adopt it or add it to `ignore`')
    }
}

# ── Optional features ───────────────────────────────────────────────────────
foreach ($f in $mFeatures.optional_features) {
    $actual  = Get-AdeOptionalFeatureState -Name $f.name
    $verdict = if ($null -eq $actual) { 'UNMEASURED' }
               elseif ($actual -eq $f.desired) { 'OK' }
               elseif (-not $f.required) { 'INFO' }
               else { 'DRIFT' }
    Add-Result (New-AdeResult -Category 'Feature' -Item $f.name -Declared $f.desired -Actual $actual -Verdict $verdict)
}

# ── Capabilities, checked through their service ─────────────────────────────
# Get-WindowsCapability is deliberately not used here. See AdeCommon.psm1.
foreach ($c in $mFeatures.capabilities) {
    if ($c.PSObject.Properties.Name -notcontains 'service' -or -not $c.service) { continue }
    $svc = Get-Service -Name $c.service.name -ErrorAction SilentlyContinue
    if (-not $svc) {
        Add-Result (New-AdeResult -Category 'Capability' -Item $c.name -Declared $c.desired -Actual 'service absent' `
            -Verdict $(if ($c.required) { 'MISSING' } else { 'INFO' }))
        continue
    }
    $actual  = "$($svc.Status)/$($svc.StartType)"
    $want    = "$($c.service.status)/$($c.service.start_type)"
    $verdict = if ($actual -eq $want) { 'OK' } elseif ($c.required) { 'DRIFT' } else { 'INFO' }
    Add-Result (New-AdeResult -Category 'Capability' -Item "$($c.name) [$($c.service.name)]" -Declared $want -Actual $actual -Verdict $verdict)
}

# ── Registry tweaks ─────────────────────────────────────────────────────────
# Reads need no elevation, including the HKLM keys used here. Only writes do.
foreach ($t in $mTweaks.registry) {
    $actual = Get-AdeRegistryValue -Path $t.path -Name $t.name
    $absentOk = ($t.PSObject.Properties.Name -contains 'absent_ok') -and $t.absent_ok
    $info     = ($t.PSObject.Properties.Name -contains 'informational') -and $t.informational

    $verdict = if ($null -eq $actual) {
                   if ($info) { 'INFO' } elseif ($absentOk) { 'OK' } else { 'DRIFT' }
               } elseif ($actual -eq $t.desired) { 'OK' }
               elseif ($info) { 'INFO' }
               else { 'DRIFT' }

    Add-Result (New-AdeResult -Category "Registry/$($t.scope)" -Item $t.id -Declared $t.desired -Actual $actual `
        -Verdict $verdict -Detail "$($t.path)\$($t.name)")
}

# ── Power ───────────────────────────────────────────────────────────────────
# powercfg output is localised; match the hex index, never the label.
$scheme = (& powercfg /getactivescheme) -replace '.*GUID:\s*([0-9a-fA-F-]+).*', '$1'
foreach ($p in $mTweaks.power.settings) {
    if ($p.PSObject.Properties.Name -notcontains 'subgroup') { continue }
    if (($p.PSObject.Properties.Name -contains 'verify_before_use') -and $p.verify_before_use) {
        Add-Result (New-AdeResult -Category 'Power' -Item $p.id -Declared $p.desired -Actual $null `
            -Verdict 'MANUAL' -Detail 'subgroup/setting alias unverified on this build — confirm with powercfg /query')
        continue
    }
    $minutes = Get-AdePowerSettingMinutes -Subgroup $p.subgroup -Setting $p.setting -Scheme $scheme
    if ($null -eq $minutes) {
        Add-Result (New-AdeResult -Category 'Power' -Item $p.id -Declared "$($p.desired) min" -Actual $null -Verdict 'UNMEASURED')
        continue
    }
    Add-Result (New-AdeResult -Category 'Power' -Item $p.id -Declared "$($p.desired) min" -Actual "$minutes min" `
        -Verdict $(if ($minutes -eq $p.desired) { 'OK' } else { 'DRIFT' }))
}

# ── Office ──────────────────────────────────────────────────────────────────
# Running an ODT /configure whose Product ID disagrees with the licensed
# install, with <RemoveMSI/> in the file, is the highest-risk action this
# repository describes. Check it; never act on it.
if ($mTweaks.PSObject.Properties['office']) {
    $o = $mTweaks.office
    $actual = Get-AdeRegistryValue -Path $o.registry_path -Name $o.value
    $verdict = if ($null -eq $actual) { 'UNMEASURED' }
               elseif ($actual -like "*$($o.declared)*") { 'OK' }
               else { 'DRIFT' }
    Add-Result (New-AdeResult -Category 'Office' -Item 'ProductReleaseIds' -Declared $o.declared -Actual $actual `
        -Verdict $verdict -Detail "use $($o.config)")
}

# ── Fonts ───────────────────────────────────────────────────────────────────
# Both locations must be checked: a per-user install is invisible to a
# machine-scope-only check, which then reports a false negative.
foreach ($f in $mTweaks.fonts) {
    $machine = Test-Path (Join-Path $env:WINDIR "Fonts/$($f.file)")
    $user    = Test-Path (Join-Path $env:LOCALAPPDATA "Microsoft/Windows/Fonts/$($f.file)")
    $actual  = if ($machine) { 'installed (machine)' } elseif ($user) { 'installed (per-user)' } else { $null }
    Add-Result (New-AdeResult -Category 'Font' -Item $f.family -Declared 'installed' -Actual $actual `
        -Verdict $(if ($actual) { 'OK' } else { 'DRIFT' }))
}

# ── Windows Terminal ────────────────────────────────────────────────────────
$termPath = [Environment]::ExpandEnvironmentVariables($mTweaks.terminal.settings_path)
if (-not (Test-Path -LiteralPath $termPath)) {
    Add-Result (New-AdeResult -Category 'Terminal' -Item 'settings.json' -Declared 'present' -Actual $null -Verdict 'UNMEASURED')
} else {
    $term = Get-Content -LiteralPath $termPath -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($c in $mTweaks.terminal.checks) {
        $actual = Get-AdeJsonPathValue -Object $term -JsonPath $c.json_path
        Add-Result (New-AdeResult -Category 'Terminal' -Item $c.id -Declared $c.desired -Actual $actual `
            -Verdict $(if ("$actual" -eq "$($c.desired)") { 'OK' } else { 'DRIFT' }) -Detail $c.json_path)
    }
}

# ── Agentic layer: does every fan-out target still reach one AGENTS.md? ──────
if (-not $AgenticRoot) {
    $oneDrive = if ($env:OneDrive) { $env:OneDrive } elseif ($env:OneDriveConsumer) { $env:OneDriveConsumer } else { $null }
    if ($oneDrive) { $AgenticRoot = Join-Path $oneDrive '_sy5tem-agentic' }
}
$contract = if ($AgenticRoot) { Join-Path $AgenticRoot 'AGENTS.md' } else { $null }

if (-not $contract -or -not (Test-Path -LiteralPath $contract)) {
    Add-Result (New-AdeResult -Category 'Agentic' -Item 'AGENTS.md (canonical)' -Declared 'present' -Actual $null `
        -Verdict 'UNMEASURED' -Detail 'pass -AgenticRoot to point at the contract directory')
} else {
    Add-Result (New-AdeResult -Category 'Agentic' -Item 'AGENTS.md (canonical)' -Declared 'present' -Actual 'present' -Verdict 'OK')

    $userHome = [Environment]::GetFolderPath('UserProfile')
    $targets = @(
        @{ Path = "$userHome\.claude\CLAUDE.md";                 Kind = 'import' }
        @{ Path = "$userHome\.codex\AGENTS.md";                  Kind = 'symlink' }
        @{ Path = "$userHome\.copilot\copilot-instructions.md";  Kind = 'symlink' }
        @{ Path = "$userHome\.gemini\GEMINI.md";                 Kind = 'import' }
        @{ Path = "$userHome\.config\opencode\opencode.json";    Kind = 'instructions' }
    )
    foreach ($t in $targets) {
        $label = $t.Path.Replace($userHome, '~')
        $item  = Get-Item -LiteralPath $t.Path -Force -ErrorAction SilentlyContinue
        if (-not $item) {
            Add-Result (New-AdeResult -Category 'Agentic' -Item $label -Declared $t.Kind -Actual $null -Verdict 'DRIFT')
            continue
        }
        $actual = switch ($t.Kind) {
            'symlink' { if ($item.LinkType -eq 'SymbolicLink') { 'symlink' } elseif ($item.LinkType) { $item.LinkType } else { 'regular file' } }
            default   {
                $text = Get-Content -LiteralPath $t.Path -Raw -ErrorAction SilentlyContinue
                if ($text -match 'AGENTS\.md') { $t.Kind } else { 'no reference' }
            }
        }
        Add-Result (New-AdeResult -Category 'Agentic' -Item $label -Declared $t.Kind -Actual $actual `
            -Verdict $(if ($actual -eq $t.Kind) { 'OK' } else { 'DRIFT' }) `
            -Detail $(if ($item.LinkType -eq 'SymbolicLink') { "-> $($item.Target)" } else { '' }))
    }

    # The published snapshot will rot. Say so out loud rather than let it rot quietly.
    $snapshot = Join-Path (Get-AdeRepoRoot) 'templates/agentic/AGENTS.example.md'
    if (Test-Path -LiteralPath $snapshot) {
        $a = (Get-FileHash -LiteralPath $snapshot -Algorithm SHA256).Hash
        $b = (Get-FileHash -LiteralPath $contract -Algorithm SHA256).Hash
        Add-Result (New-AdeResult -Category 'Agentic' -Item 'AGENTS.example.md snapshot' `
            -Declared 'matches canonical' -Actual $(if ($a -eq $b) { 'matches' } else { 'diverged' }) `
            -Verdict $(if ($a -eq $b) { 'OK' } else { 'INFO' }) `
            -Detail 'snapshot by design; INFO means refresh it or accept the date stamp')
    }
}

# ── Manual runbook items, listed so they are never silently dropped ──────────
foreach ($m in @(
    'USB 省電模式 = 關閉 (per-device, Device Manager)',
    '鎖定畫面小工具 = 關閉 (Settings > 個人化 > 鎖定畫面)',
    '開始 > 資料夾 = 設定、檔案總管 (VisiblePlaces is an undocumented REG_BINARY blob)',
    '重新命名電腦 (Settings > 系統 > 首頁)',
    '電池百分比 = 開啟 (Settings > 系統 > 電源和電池)',
    'Visual C++ Build Tools workload components',
    'Firefox about:config prefs (assets/windows/firefox/user.js)'
)) {
    Add-Result (New-AdeResult -Category 'Manual' -Item $m -Declared 'see runbook' -Actual $null -Verdict 'MANUAL')
}

# ── Output ──────────────────────────────────────────────────────────────────
if ($Format -eq 'Json') {
    $results | ConvertTo-Json -Depth 5
    $bad = @($results | Where-Object Verdict -in 'DRIFT', 'MISSING', 'CONTRADICTION')
    exit $(if ($bad.Count) { 1 } elseif (@($results | Where-Object Verdict -eq 'UNMEASURED').Count) { 3 } else { 0 })
}

exit ($results | Write-AdeReport -Quiet:$Quiet)
