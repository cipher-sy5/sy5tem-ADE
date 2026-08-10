#Requires -Version 7.0
<#
.SYNOPSIS
    Bring Windows optional features and capabilities to the state declared in
    manifest/features.windows.jsonc.

.DESCRIPTION
    Requires elevation to change anything; reads work without it, so -WhatIf is
    useful from a normal shell.

    Reboots are REPORTED, never performed. -NoRestart is always passed.

    需要提權才能變更；讀取不需要，所以在一般 shell 裡跑 -WhatIf 是有意義的。
    需要重開機時只回報，絕不自己重開。

    Note what this script deliberately does NOT do: it does not enable
    Microsoft-Windows-Subsystem-Linux, and it does not enable Hyper-V. The
    original checklist asked for both. The Store build of WSL needs only
    VirtualMachinePlatform, and Hyper-V changes the behaviour of every other
    hypervisor on the machine. See the manifest for the full reasoning.

.PARAMETER IncludeOptIn
    Also act on features marked `opt_in` (Hyper-V, Windows Sandbox).

.EXAMPLE
    ./Enable-WindowsFeatures.ps1 -WhatIf
#>
[CmdletBinding(SupportsShouldProcess)]
param([switch]$IncludeOptIn, [switch]$Quiet)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..' 'lib' 'AdeCommon.psm1') -Force
$null = Test-AdeHost

$manifest = Get-AdeManifest -Name features
$results  = [System.Collections.Generic.List[object]]::new()
$elevated = Test-AdeElevated
$rebootNeeded = $false

if (-not $elevated -and -not $WhatIfPreference) {
    [void](Assert-AdeElevated -ForWhat 'Changing Windows optional features')
}

foreach ($f in $manifest.optional_features) {
    $optIn = ($f.PSObject.Properties['opt_in']) -and $f.opt_in
    if ($optIn -and -not $IncludeOptIn) {
        $results.Add((New-AdeResult -Category 'Feature' -Item $f.name -Declared $f.desired `
            -Actual (Get-AdeOptionalFeatureState -Name $f.name) -Verdict 'INFO' -Detail 'opt-in; pass -IncludeOptIn'))
        continue
    }

    # CIM, not Get-WindowsOptionalFeature. See AdeCommon.psm1 for why.
    $actual = Get-AdeOptionalFeatureState -Name $f.name
    if ($null -eq $actual) {
        $results.Add((New-AdeResult -Category 'Feature' -Item $f.name -Declared $f.desired -Actual $null -Verdict 'UNMEASURED'))
        continue
    }
    if ($actual -eq $f.desired) {
        $results.Add((New-AdeResult -Category 'Feature' -Item $f.name -Declared $f.desired -Actual $actual -Verdict 'OK'))
        continue
    }
    if (-not $elevated) {
        $results.Add((New-AdeResult -Category 'Feature' -Item $f.name -Declared $f.desired -Actual $actual `
            -Verdict 'DRIFT' -Detail 'needs elevation to change'))
        continue
    }
    if ($PSCmdlet.ShouldProcess($f.name, "set to $($f.desired)")) {
        if ($f.desired -eq 'Enabled') {
            $r = Enable-WindowsOptionalFeature -Online -FeatureName $f.name -All -NoRestart
        } else {
            $r = Disable-WindowsOptionalFeature -Online -FeatureName $f.name -NoRestart
        }
        if ($r.RestartNeeded) { $rebootNeeded = $true }
        $results.Add((New-AdeResult -Category 'Feature' -Item $f.name -Declared $f.desired -Actual $actual `
            -Verdict 'OK' -Detail $(if ($r.RestartNeeded) { 'changed — RESTART REQUIRED' } else { 'changed' })))
    } else {
        $results.Add((New-AdeResult -Category 'Feature' -Item $f.name -Declared $f.desired -Actual $actual `
            -Verdict 'DRIFT' -Detail 'would change'))
    }
}

foreach ($c in $manifest.capabilities) {
    if (-not $c.required) { continue }

    # dism /Get-CapabilityInfo with /English: Get-WindowsCapability throws
    # under non-elevated pwsh 7 and hangs past two minutes.
    $info = & dism.exe /Online /Get-CapabilityInfo /CapabilityName:$($c.name) /English 2>&1 | Out-String
    $installed = $info -match '(?im)^\s*State\s*:\s*Installed'

    if ($installed) {
        $results.Add((New-AdeResult -Category 'Capability' -Item $c.name -Declared 'Installed' -Actual 'Installed' -Verdict 'OK'))
    } elseif (-not $elevated) {
        $results.Add((New-AdeResult -Category 'Capability' -Item $c.name -Declared 'Installed' -Actual 'not installed' `
            -Verdict 'MISSING' -Detail 'needs elevation to add'))
    } elseif ($PSCmdlet.ShouldProcess($c.name, 'Add-WindowsCapability')) {
        $r = Add-WindowsCapability -Online -Name $c.name
        if ($r.RestartNeeded) { $rebootNeeded = $true }
        $results.Add((New-AdeResult -Category 'Capability' -Item $c.name -Declared 'Installed' -Actual 'installed' -Verdict 'OK'))
    }

    # The start type is the part that decides whether the service survives a
    # reboot — the original checklist stopped at the dism line and never said so.
    if ($c.PSObject.Properties['service'] -and $c.service) {
        $svc = Get-Service -Name $c.service.name -ErrorAction SilentlyContinue
        if ($svc -and "$($svc.StartType)" -ne $c.service.start_type) {
            if ($elevated -and $PSCmdlet.ShouldProcess($c.service.name, "set StartupType to $($c.service.start_type)")) {
                Set-Service -Name $c.service.name -StartupType $c.service.start_type
                if ($c.service.status -eq 'Running' -and $svc.Status -ne 'Running') { Start-Service -Name $c.service.name }
                $results.Add((New-AdeResult -Category 'Service' -Item $c.service.name -Declared $c.service.start_type -Actual "$($svc.StartType)" -Verdict 'OK' -Detail 'changed'))
            } else {
                $results.Add((New-AdeResult -Category 'Service' -Item $c.service.name -Declared $c.service.start_type -Actual "$($svc.StartType)" -Verdict 'DRIFT'))
            }
        } elseif ($svc) {
            $results.Add((New-AdeResult -Category 'Service' -Item $c.service.name -Declared $c.service.start_type -Actual "$($svc.StartType)" -Verdict 'OK'))
        }
    }
}

if ($rebootNeeded) {
    Write-Warning 'A restart is required before these changes take effect. This script will not restart for you.'
    Write-Warning '需要重新開機才會生效。本腳本不會自動重開。'
}

exit ($results | Write-AdeReport -Quiet:$Quiet)
