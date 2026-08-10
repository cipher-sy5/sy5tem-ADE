#Requires -Version 7.0
<#
.SYNOPSIS
    Install the packages declared in manifest/packages.windows.jsonc.

.DESCRIPTION
    Installs what is missing. Never uninstalls anything.

    A sync tool that treats "installed but undeclared" as "remove" would wipe a
    working machine on its first run — roughly twenty packages here are
    installed and not yet in the manifest. Use `Test-AdeDrift -IncludeUndeclared`
    to review those and adopt them deliberately.

    只安裝缺少的東西，永不解除安裝。把「已安裝但未宣告」當成「該移除」的同步
    工具，第一次跑就會清掉一台能用的機器。

    Elevation is not required by this script, but individual winget packages
    raise their own UAC prompts, so an unelevated run is ATTENDED — expect to
    click. Use -Unattended to skip everything that cannot install silently.

.PARAMETER State
    Which declared states to act on. Default: required only.

.PARAMETER Unattended
    Skip msstore packages (they can demand a Microsoft account sign-in) and
    anything marked manual.

.EXAMPLE
    ./Install-Packages.ps1 -WhatIf
.EXAMPLE
    ./Install-Packages.ps1 -State required,optional
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [ValidateSet('required', 'optional', 'planned')][string[]]$State = @('required'),
    [switch]$Unattended,
    [switch]$Quiet
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..' 'lib' 'AdeCommon.psm1') -Force
$null = Test-AdeHost

$manifest  = Get-AdeManifest -Name packages
$wingetIds = Get-AdeInstalledWingetId
$npmIds    = Get-AdeInstalledNpmGlobal
$results   = [System.Collections.Generic.List[object]]::new()

foreach ($p in $manifest.packages) {
    if ($p.state -notin $State) { continue }

    # Flags are emitted here, never typed per line. That is what makes the
    # EN DASH bug in the predecessor file (`–silent` instead of `--silent`,
    # which silently disabled the flag) structurally impossible to reintroduce.
    switch ($p.source) {

        { $_ -in 'winget', 'msstore' } {
            if ($_ -eq 'msstore' -and $Unattended) {
                $results.Add((New-AdeResult -Category "Package/$_" -Item $p.id -Declared $p.state -Actual $null `
                    -Verdict 'MANUAL' -Detail 'msstore skipped in -Unattended: may require an MSA sign-in'))
                break
            }
            if ($wingetIds.Contains($p.id)) {
                $results.Add((New-AdeResult -Category "Package/$_" -Item $p.id -Declared $p.state -Actual 'installed' -Verdict 'OK'))
                break
            }
            $wingetArgs = @(
                'install', '--id', $p.id, '--exact', '--source', $_,
                '--accept-package-agreements', '--accept-source-agreements',
                '--silent', '--disable-interactivity'
            )
            if ($p.PSObject.Properties['install_override']) { $wingetArgs += @('--override', $p.install_override) }

            if ($PSCmdlet.ShouldProcess($p.id, "winget install")) {
                & winget @wingetArgs
                # 0x8A15002B / -1978335189 = "no applicable update", i.e. already current.
                $ok = ($LASTEXITCODE -eq 0) -or ($LASTEXITCODE -eq -1978335189)
                $results.Add((New-AdeResult -Category "Package/$_" -Item $p.id -Declared $p.state `
                    -Actual $(if ($ok) { 'installed' } else { "winget exit $LASTEXITCODE" }) `
                    -Verdict $(if ($ok) { 'OK' } else { 'MISSING' })))
            } else {
                $results.Add((New-AdeResult -Category "Package/$_" -Item $p.id -Declared $p.state -Actual 'absent' `
                    -Verdict 'DRIFT' -Detail 'would install'))
            }
            break
        }

        'npm' {
            if ($npmIds.Contains($p.id)) {
                $results.Add((New-AdeResult -Category 'Package/npm' -Item $p.id -Declared $p.state -Actual 'installed' -Verdict 'OK'))
                break
            }
            if ($PSCmdlet.ShouldProcess($p.id, 'npm install -g')) {
                & npm install -g $p.id
                $ok = $LASTEXITCODE -eq 0
                $results.Add((New-AdeResult -Category 'Package/npm' -Item $p.id -Declared $p.state `
                    -Actual $(if ($ok) { 'installed' } else { "npm exit $LASTEXITCODE" }) `
                    -Verdict $(if ($ok) { 'OK' } else { 'MISSING' })))
            } else {
                $results.Add((New-AdeResult -Category 'Package/npm' -Item $p.id -Declared $p.state -Actual 'absent' `
                    -Verdict 'DRIFT' -Detail 'would install'))
            }
            break
        }

        default {
            $results.Add((New-AdeResult -Category "Package/$($p.source)" -Item $p.id -Declared $p.state -Actual $null `
                -Verdict 'MANUAL' -Detail 'vendor installer — see docs/*/windows/40-software.md'))
        }
    }
}

exit ($results | Write-AdeReport -Quiet:$Quiet)
