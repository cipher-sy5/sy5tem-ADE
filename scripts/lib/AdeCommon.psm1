#Requires -Version 7.0
<#
    AdeCommon.psm1 — shared helpers for the sy5tem-ADE scripts.

    Importing this module has no side effects. It reads nothing and writes
    nothing until you call something.

    House rules enforced here, so no individual script has to remember them:

      * Every mutation goes through ShouldProcess, so -WhatIf works everywhere.
      * Elevation is a soft check that fails with the exact re-launch command,
        never a #Requires -RunAsAdministrator (which would make the script
        impossible to -WhatIf or to import for testing) and never a silent
        self-elevation (which moves the audit trail into a window you did not
        open).
      * Registry writes back up the prior value first.
      * Results are objects on the pipeline. Formatting is the caller's job.
        No Write-Host for anything a caller might want to consume.

    匯入本模組沒有副作用。共同規範集中在這裡，個別腳本不必各自記得。
#>

Set-StrictMode -Version Latest

# Verdicts used across check and apply results.
$script:AdeVerdicts = @{
    OK            = 'OK'            # declared state matches actual
    DRIFT         = 'DRIFT'         # declared and actual disagree
    MISSING       = 'MISSING'       # required, not present
    UNDECLARED    = 'UNDECLARED'    # present, not in the manifest
    CONTRADICTION = 'CONTRADICTION' # evaluated-out, but present anyway
    INFO          = 'INFO'          # reported, never a failure
    MANUAL        = 'MANUAL'        # no machine-readable form; runbook item
    UNMEASURED    = 'UNMEASURED'    # could not be determined (never "pass")
}

function Get-AdeRepoRoot {
    <#  Resolve the repository root from this module's location.  #>
    [CmdletBinding()]
    param()
    (Resolve-Path (Join-Path $PSScriptRoot '..' '..')).Path
}

function Test-AdeElevated {
    <#  True when the current process is running as Administrator.  #>
    [CmdletBinding()]
    param()
    ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()
    ).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Assert-AdeElevated {
    <#
        Soft elevation gate. Prints the exact command to re-launch with and
        returns $false; the caller decides whether to skip a phase or stop.
    #>
    [CmdletBinding()]
    param([string]$ForWhat = 'this operation')

    if (Test-AdeElevated) { return $true }

    $cmd = if ($MyInvocation.PSCommandPath) { $MyInvocation.PSCommandPath } else { '<script>' }
    Write-Warning @"
$ForWhat requires Administrator. Nothing was changed.
需要系統管理員權限，未做任何變更。

Re-launch with:
    Start-Process pwsh -Verb RunAs -ArgumentList '-NoProfile','-File','$cmd'
"@
    return $false
}

function Test-AdeHost {
    <#
        Refuse to run anywhere the manifests were not written for.
        Hard-fails below Windows 11; warns (does not fail) on a different build,
        because hard-failing on any build but 26200 makes the repo useless the
        day after the next Windows update.
    #>
    [CmdletBinding()]
    param([int]$ExpectedBuild = 26200)

    if (-not $IsWindows) { throw 'sy5tem-ADE Windows scripts run on Windows only.' }
    if ($PSVersionTable.PSVersion.Major -lt 7) { throw 'PowerShell 7+ required (Windows PowerShell 5.1 is not enough).' }

    $build = [int](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -Name CurrentBuildNumber).CurrentBuildNumber
    if ($build -lt 22000) { throw "Windows 11 required. This machine reports build $build." }
    if ($build -ne $ExpectedBuild) {
        Write-Warning "Manifests were written against build $ExpectedBuild; this machine is build $build. Registry and feature surfaces may differ."
    }
    [pscustomobject]@{ Build = $build; Elevated = (Test-AdeElevated); PSVersion = $PSVersionTable.PSVersion }
}

function Get-AdeManifest {
    <#
        Load a manifest from manifest/*.jsonc.

        JSONC, not YAML, on purpose: PowerShell 7's ConvertFrom-Json accepts
        // and /* */ comments and trailing commas natively, so this needs no
        gallery module. A YAML manifest would require powershell-yaml, which
        the bootstrap would have to install before it could read the manifest
        that tells it what to install.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateSet('packages', 'features', 'tweaks')][string]$Name,
        [string]$RepoRoot = (Get-AdeRepoRoot)
    )
    $path = Join-Path $RepoRoot "manifest/$Name.windows.jsonc"
    if (-not (Test-Path $path)) { throw "Manifest not found: $path" }
    Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
}

function New-AdeResult {
    <#  The one record shape every script emits. Formatting is the caller's job.  #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Category,
        [Parameter(Mandatory)][string]$Item,
        $Declared,
        $Actual,
        [Parameter(Mandatory)][string]$Verdict,
        [string]$Detail = ''
    )
    [pscustomobject]@{
        PSTypeName = 'Ade.Result'
        Category   = $Category
        Item       = $Item
        Declared   = if ($null -eq $Declared) { '<none>' } else { "$Declared" }
        Actual     = if ($null -eq $Actual) { '<absent>' } else { "$Actual" }
        Verdict    = $Verdict
        Detail     = $Detail
    }
}

function Write-AdeReport {
    <#
        Render results as the three-column report, and return the exit code the
        caller should use: 0 clean, 1 drift found, 3 something unmeasured.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipeline)][object[]]$Result,
        [switch]$Quiet
    )
    begin { $all = [System.Collections.Generic.List[object]]::new() }
    process { foreach ($r in $Result) { $all.Add($r) } }
    end {
        if (-not $Quiet) {
            $all | Format-Table Category, Item, Declared, Actual, Verdict -AutoSize | Out-String -Width 200 | Write-Information -InformationAction Continue
        }

        $bad        = @($all | Where-Object Verdict -in 'DRIFT', 'MISSING', 'CONTRADICTION')
        $unmeasured = @($all | Where-Object Verdict -eq 'UNMEASURED')
        $summary = '{0} checks — OK {1}, DRIFT {2}, MISSING {3}, CONTRADICTION {4}, UNDECLARED {5}, INFO {6}, MANUAL {7}, UNMEASURED {8}' -f
            $all.Count,
            @($all | Where-Object Verdict -eq 'OK').Count,
            @($all | Where-Object Verdict -eq 'DRIFT').Count,
            @($all | Where-Object Verdict -eq 'MISSING').Count,
            @($all | Where-Object Verdict -eq 'CONTRADICTION').Count,
            @($all | Where-Object Verdict -eq 'UNDECLARED').Count,
            @($all | Where-Object Verdict -eq 'INFO').Count,
            @($all | Where-Object Verdict -eq 'MANUAL').Count,
            $unmeasured.Count
        if (-not $Quiet) { Write-Information $summary -InformationAction Continue }

        if ($bad.Count -gt 0) { return 1 }
        if ($unmeasured.Count -gt 0) { return 3 }  # never report unmeasured as a pass
        return 0
    }
}

function Get-AdeRegistryValue {
    <#  Read a value, returning $null when the key or value is absent. Never throws.  #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$Name)
    try {
        $item = Get-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction Stop
        $item.$Name
    } catch { $null }
}

function Backup-AdeFile {
    <#
        Copy a file to <name>.bak.yyyyMMdd-HHmmss next to itself.
        Matches the backup convention already used elsewhere on this machine.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    $dest = '{0}.bak.{1}' -f $Path, (Get-Date -Format 'yyyyMMdd-HHmmss')
    if ($PSCmdlet.ShouldProcess($Path, "back up to $dest")) {
        Copy-Item -LiteralPath $Path -Destination $dest -Force
        return $dest
    }
    return $null
}

function Set-AdeRegistryValue {
    <#
        Idempotent registry write with a backup of the prior state.

        Returns an Ade.Result. Writes nothing when the value already matches.
        Exports the whole key to $BackupDir before touching it, and reports the
        prior value so the caller can generate an undo .reg — `reg export` alone
        cannot express "this value did not exist before".

        ⚠️ CALLERS MUST PASS -WhatIf:$WhatIfPreference EXPLICITLY.

        This function lives in a module. `-WhatIf` on the calling script sets
        $WhatIfPreference in the SCRIPT's scope, and a module function's scope
        chain is rooted in the module, not in its caller — so it never sees it.
        ShouldProcess then returns $true and the write happens during what the
        operator believes is a dry run. That is not theoretical: it happened
        during this repository's own first dry run and silently changed four
        registry values.

        ⚠️ 呼叫端必須明確傳入 -WhatIf:$WhatIfPreference。
        本函式在 module 內，而 -WhatIf 設定的 $WhatIfPreference 屬於呼叫端腳本
        範圍；module 函式的範圍鏈以 module 為根，看不到它 —— ShouldProcess 會回
        $true，於是「乾跑」照樣寫入。這不是理論問題：本倉庫第一次乾跑就這樣
        無聲改掉了四個登錄檔值。
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)]$Value,
        [ValidateSet('DWord', 'String', 'ExpandString', 'QWord', 'Binary')][string]$Type = 'DWord',
        [string]$BackupDir,
        [string]$Category = 'Registry'
    )

    $keyExists = Test-Path -LiteralPath $Path
    $current   = Get-AdeRegistryValue -Path $Path -Name $Name

    if ($null -ne $current -and $current -eq $Value) {
        return New-AdeResult -Category $Category -Item "$Path\$Name" -Declared $Value -Actual $current -Verdict 'OK'
    }

    if ($BackupDir -and $keyExists) {
        if (-not (Test-Path $BackupDir)) { New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null }
        $regPath  = $Path -replace '^HKLM:', 'HKLM' -replace '^HKCU:', 'HKCU'
        $safeName = ($Path -replace '[:\\{}]', '_')
        & reg.exe export $regPath (Join-Path $BackupDir "$safeName.reg") /y 2>&1 | Out-Null
    }

    if ($PSCmdlet.ShouldProcess("$Path\$Name", "set to $Value (was: $(if ($null -eq $current) { '<absent>' } else { $current }))")) {
        if (-not $keyExists) { New-Item -Path $Path -Force | Out-Null }
        New-ItemProperty -LiteralPath $Path -Name $Name -Value $Value -PropertyType $Type -Force | Out-Null
    }

    New-AdeResult -Category $Category -Item "$Path\$Name" -Declared $Value -Actual $current -Verdict 'DRIFT' `
        -Detail $(if ($WhatIfPreference) { 'would change' } else { 'changed' })
}

function Get-AdeInstalledWingetId {
    <#
        Every package identifier winget knows to be installed, as a HashSet.

        Uses `winget export` (one call, machine-readable) rather than parsing
        `winget list`, whose column headers are localised — on a zh-TW machine
        they are 名稱/識別碼/版本/來源, and any parser keyed to English breaks
        silently rather than loudly.

        Caveat, stated rather than hidden: winget export only reports packages
        it can map back to a manifest. Store apps and anything installed outside
        winget will not appear, so callers must treat "absent here" as
        "unknown to winget", not as "not installed".
    #>
    [CmdletBinding()]
    param()
    $set  = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $tmp  = Join-Path ([System.IO.Path]::GetTempPath()) ("ade-winget-{0}.json" -f [guid]::NewGuid())
    try {
        & winget export --output $tmp --accept-source-agreements --disable-interactivity 2>&1 | Out-Null
        if (Test-Path $tmp) {
            $data = Get-Content $tmp -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($src in $data.Sources) {
                foreach ($pkg in $src.Packages) { [void]$set.Add($pkg.PackageIdentifier) }
            }
        }
    } catch {
        Write-Warning "winget export failed: $($_.Exception.Message)"
    } finally {
        if (Test-Path $tmp) { Remove-Item $tmp -Force -ErrorAction SilentlyContinue }
    }
    , $set
}

function Get-AdeInstalledNpmGlobal {
    <#  Globally installed npm package names, as a HashSet.  #>
    [CmdletBinding()]
    param()
    $set = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    try {
        $json = & npm ls -g --depth=0 --json 2>$null | Out-String
        if ($json.Trim()) {
            $data = $json | ConvertFrom-Json
            if ($data.PSObject.Properties.Name -contains 'dependencies' -and $data.dependencies) {
                foreach ($p in $data.dependencies.PSObject.Properties.Name) { [void]$set.Add($p) }
            }
        }
    } catch {
        Write-Warning "npm ls -g failed: $($_.Exception.Message)"
    }
    , $set
}

function Get-AdeOptionalFeatureState {
    <#
        Optional feature state via CIM.

        NOT Get-WindowsOptionalFeature: under non-elevated pwsh 7 that cmdlet
        throws "類別未登錄" and hangs past 120 seconds. CIM answers instantly
        and needs no elevation. The same applies to Get-WindowsCapability.
        Please do not switch these back.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Name)
    $f = Get-CimInstance -ClassName Win32_OptionalFeature -Filter "Name='$Name'" -ErrorAction SilentlyContinue
    if (-not $f) { return $null }
    switch ([int]$f.InstallState) {
        1 { 'Enabled' }; 2 { 'Disabled' }; 3 { 'Absent' }; default { "Unknown($($f.InstallState))" }
    }
}

function Get-AdePowerSettingMinutes {
    <#
        Current AC index for a power setting, in minutes; $null when unreadable.

        Anchors on the literal token "AC", which powercfg does NOT localise
        (zh-TW prints "目前的 AC 電源設定索引: 0x0000012c"). Never count hex
        values positionally — the min/max/increment lines above also match and
        their number varies by setting.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Subgroup,
        [Parameter(Mandatory)][string]$Setting,
        [string]$Scheme = 'SCHEME_CURRENT'
    )
    $raw = & powercfg /query $Scheme $Subgroup $Setting 2>$null
    foreach ($line in $raw) {
        if ($line -match '\bAC\b.*?(0x[0-9a-fA-F]{8})') {
            return [int]([Convert]::ToInt64($Matches[1], 16) / 60)
        }
    }
    $null
}

function Get-AdeJsonPathValue {
    <#  Read a dotted path out of a parsed JSON object; $null when any hop is missing.  #>
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Object, [Parameter(Mandatory)][string]$JsonPath)
    $node = $Object
    foreach ($seg in $JsonPath.Split('.')) {
        if ($null -eq $node) { return $null }
        # Indexer, not `.Properties.Name -contains`: on an empty PSCustomObject
        # the latter throws under Set-StrictMode instead of answering "no".
        if (-not $node.PSObject.Properties[$seg]) { return $null }
        $node = $node.$seg
    }
    $node
}

function Merge-AdeJson {
    <#
        Deep-merge $Fragment into $Base and return the result.
        Unknown keys in $Base are preserved — this is what makes it safe to
        apply a fragment to a settings file full of machine-specific GUIDs.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Base, [Parameter(Mandatory)]$Fragment)

    if ($null -eq $Base) { return $Fragment }
    if ($Fragment -isnot [psobject] -or $Fragment -is [array]) { return $Fragment }

    foreach ($prop in $Fragment.PSObject.Properties) {
        $has = $Base.PSObject.Properties.Name -contains $prop.Name
        if ($has -and $Base.$($prop.Name) -is [psobject] -and $prop.Value -is [psobject] -and
            $Base.$($prop.Name) -isnot [array] -and $prop.Value -isnot [array]) {
            $Base.$($prop.Name) = Merge-AdeJson -Base $Base.$($prop.Name) -Fragment $prop.Value
        } elseif ($has) {
            $Base.$($prop.Name) = $prop.Value
        } else {
            $Base | Add-Member -NotePropertyName $prop.Name -NotePropertyValue $prop.Value
        }
    }
    $Base
}

Export-ModuleMember -Function `
    Get-AdeRepoRoot, Test-AdeElevated, Assert-AdeElevated, Test-AdeHost, Get-AdeManifest,
    New-AdeResult, Write-AdeReport, Get-AdeRegistryValue, Backup-AdeFile, Set-AdeRegistryValue,
    Get-AdeInstalledWingetId, Get-AdeInstalledNpmGlobal, Get-AdeOptionalFeatureState,
    Get-AdePowerSettingMinutes, Get-AdeJsonPathValue, Merge-AdeJson
