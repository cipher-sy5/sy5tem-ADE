#Requires -Version 7.0
<#
.SYNOPSIS
    Wire every agent CLI to one canonical AGENTS.md, and drop the templated
    tool configs.

.DESCRIPTION
    Six tools, five mechanisms, one contract file. This is the part of the
    machine that no installer rebuilds for you.

    六個工具、五種機制、一份契約檔。這是沒有任何安裝程式會幫你重建的部分。

    Idempotent: running it twice must produce zero changes the second time.
    That is the acceptance test for this script.

    ⚠️ This script writes into your home directory (~/.claude, ~/.codex,
    ~/.gemini, ~/.copilot, ~/.config/opencode). Everything it touches is backed
    up as <file>.bak.yyyyMMdd-HHmmss first. It never reads, writes, or moves any
    credential file — see templates/agentic/README.md for the exclusion list.

    ⚠️ 本腳本會寫入家目錄。所有被動到的檔案都會先備份。
       它不讀、不寫、不搬任何憑證檔。

.PARAMETER AgenticRoot
    Directory holding the canonical AGENTS.md.
    Default: $env:OneDrive\_sy5tem-agentic

.PARAMETER LinkMode
    Auto (default) — symlink if possible, else hardlink, else copy.
    Symlink / Hardlink / Copy — force one and fail loudly if it is not possible.

.EXAMPLE
    ./Install-AgenticLayer.ps1 -WhatIf
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$AgenticRoot,
    [ValidateSet('Auto', 'Symlink', 'Hardlink', 'Copy')][string]$LinkMode = 'Auto',
    [switch]$SkipToolConfigs,
    [switch]$Quiet
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..' 'lib' 'AdeCommon.psm1') -Force
$null = Test-AdeHost

$repoRoot = Get-AdeRepoRoot
$userHome = [Environment]::GetFolderPath('UserProfile')
$results  = [System.Collections.Generic.List[object]]::new()

# ── Locate the contract ─────────────────────────────────────────────────────
if (-not $AgenticRoot) {
    $oneDrive = if ($env:OneDrive) { $env:OneDrive } elseif ($env:OneDriveConsumer) { $env:OneDriveConsumer } else { $null }
    if ($oneDrive) { $AgenticRoot = Join-Path $oneDrive '_sy5tem-agentic' }
}
if (-not $AgenticRoot -or -not (Test-Path -LiteralPath (Join-Path $AgenticRoot 'AGENTS.md'))) {
    Write-Error @"
Canonical AGENTS.md not found. Pass -AgenticRoot <dir>.
找不到正典 AGENTS.md，請用 -AgenticRoot 指定目錄。

If you are setting this up from scratch, start from the snapshot:
    templates/agentic/AGENTS.example.md
"@
    exit 2
}
$contract = (Resolve-Path (Join-Path $AgenticRoot 'AGENTS.md')).Path

# ── Can we make symlinks? ───────────────────────────────────────────────────
$devMode  = $null -ne (Get-AdeRegistryValue -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock' -Name 'AllowDevelopmentWithoutDevLicense')
$elevated = Test-AdeElevated
$canSymlink = $devMode -or $elevated

if (-not $canSymlink -and $LinkMode -in 'Auto', 'Symlink') {
    Write-Warning @"
Symbolic links need Developer Mode or elevation; this session has neither.
symlink 需要開發人員模式或提權，本次工作階段兩者皆無。

  Auto     -> falling back to a same-volume hardlink, then to a copy.
  Symlink  -> will fail (that is what you asked for).

A hardlink works, but it breaks if OneDrive replaces the file during a sync,
so it is a fallback and not an equal. To get real symlinks:
  Settings > 系統 > 開發人員專用 > 開發人員模式, or re-run elevated.
"@
}

function Set-AdeLink {
    <#  Idempotent link/copy of one file. Returns an Ade.Result.  #>
    [CmdletBinding(SupportsShouldProcess)]
    param([string]$Path, [string]$Target, [string]$Label)

    $existing = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if ($existing -and $existing.LinkType -eq 'SymbolicLink' -and $existing.Target -eq $Target) {
        return New-AdeResult -Category 'Agentic' -Item $Label -Declared 'symlink' -Actual 'symlink' -Verdict 'OK'
    }
    if ($existing -and $existing.LinkType -eq 'HardLink') {
        return New-AdeResult -Category 'Agentic' -Item $Label -Declared 'link' -Actual 'hardlink' -Verdict 'OK' -Detail 'hardlink fallback in place'
    }

    $parent = Split-Path $Path -Parent
    if (-not (Test-Path $parent)) {
        if ($PSCmdlet.ShouldProcess($parent, 'create directory')) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    }

    if (-not $PSCmdlet.ShouldProcess($Path, "link to $Target")) {
        return New-AdeResult -Category 'Agentic' -Item $Label -Declared 'link' -Actual $(if ($existing) { 'regular file' } else { $null }) -Verdict 'DRIFT' -Detail 'would link'
    }

    if ($existing) {
        $bak = Backup-AdeFile -Path $Path
        # Delete through the link object, never Remove-Item -Recurse: removing a
        # directory link recursively can delete the TARGET's contents.
        $existing.Delete()
        Write-Verbose "backed up to $bak"
    }

    $order = switch ($LinkMode) {
        'Auto'     { if ($canSymlink) { @('SymbolicLink', 'HardLink', 'Copy') } else { @('HardLink', 'Copy') } }
        'Symlink'  { @('SymbolicLink') }
        'Hardlink' { @('HardLink') }
        'Copy'     { @('Copy') }
    }

    foreach ($kind in $order) {
        try {
            if ($kind -eq 'Copy') {
                Copy-Item -LiteralPath $Target -Destination $Path -Force
                return New-AdeResult -Category 'Agentic' -Item $Label -Declared 'link' -Actual 'copy' -Verdict 'INFO' `
                    -Detail 'DEGRADED: a copy does not track edits to the contract'
            }
            New-Item -ItemType $kind -Path $Path -Target $Target -Force | Out-Null
            return New-AdeResult -Category 'Agentic' -Item $Label -Declared 'link' -Actual $kind -Verdict 'OK'
        } catch {
            Write-Verbose "$kind failed for ${Path}: $($_.Exception.Message)"
        }
    }
    New-AdeResult -Category 'Agentic' -Item $Label -Declared 'link' -Actual $null -Verdict 'MISSING' -Detail 'every link strategy failed'
}

function Set-AdeTextFile {
    <#  Idempotent write of rendered template text.  #>
    [CmdletBinding(SupportsShouldProcess)]
    param([string]$Path, [string]$Content, [string]$Label, [string]$Category = 'Agentic')

    if (Test-Path -LiteralPath $Path) {
        $current = Get-Content -LiteralPath $Path -Raw -ErrorAction SilentlyContinue
        if ($current -eq $Content) {
            return New-AdeResult -Category $Category -Item $Label -Declared 'templated' -Actual 'current' -Verdict 'OK'
        }
    }
    if (-not $PSCmdlet.ShouldProcess($Path, 'write from template')) {
        return New-AdeResult -Category $Category -Item $Label -Declared 'templated' -Actual 'differs' -Verdict 'DRIFT' -Detail 'would write'
    }
    $parent = Split-Path $Path -Parent
    if (-not (Test-Path $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    $bak = Backup-AdeFile -Path $Path
    [System.IO.File]::WriteAllText($Path, $Content, (New-Object System.Text.UTF8Encoding($false)))
    New-AdeResult -Category $Category -Item $Label -Declared 'templated' -Actual 'written' -Verdict 'OK' -Detail $(if ($bak) { "backup: $bak" } else { 'new file' })
}

# ── 1. The two NTFS symlinks ────────────────────────────────────────────────
$results.Add((Set-AdeLink -Path (Join-Path $userHome '.codex/AGENTS.md')                 -Target $contract -Label '~/.codex/AGENTS.md'))
$results.Add((Set-AdeLink -Path (Join-Path $userHome '.copilot/copilot-instructions.md') -Target $contract -Label '~/.copilot/copilot-instructions.md'))

# ── 2. Claude Code: an @ import, and a relative path works here ─────────────
$results.Add((Set-AdeTextFile -Path (Join-Path $userHome '.claude/CLAUDE.md') -Label '~/.claude/CLAUDE.md' `
    -Content "# CLAUDE.md`n`n@~/OneDrive/_sy5tem-agentic/AGENTS.md`n"))

# ── 3. Gemini: an @ import that needs an absolute path ──────────────────────
$geminiTemplate = Get-Content -LiteralPath (Join-Path $repoRoot 'templates/agentic/gemini/GEMINI.md.template') -Raw
$results.Add((Set-AdeTextFile -Path (Join-Path $userHome '.gemini/GEMINI.md') -Label '~/.gemini/GEMINI.md' `
    -Content ($geminiTemplate -replace '\{\{AGENTS_MD\}\}', ($contract -replace '\\', '/'))))

# ── 4. opencode: merge the instructions array, keep everything else ─────────
# The live file carries machine-specific MCP configuration. Merging is the only
# safe move; templating the whole file would break it.
$opencodePath = Join-Path $userHome '.config/opencode/opencode.json'
if (Test-Path -LiteralPath $opencodePath) {
    $oc = Get-Content -LiteralPath $opencodePath -Raw -Encoding UTF8 | ConvertFrom-Json
    $want = @('~/OneDrive/_sy5tem-agentic/AGENTS.md')
    $has  = $oc.PSObject.Properties['instructions'] -and (@($oc.instructions) -join '|') -match 'AGENTS\.md'
    if ($has) {
        $results.Add((New-AdeResult -Category 'Agentic' -Item '~/.config/opencode/opencode.json' -Declared 'instructions' -Actual 'instructions' -Verdict 'OK'))
    } elseif ($PSCmdlet.ShouldProcess($opencodePath, 'add instructions -> AGENTS.md')) {
        $bak = Backup-AdeFile -Path $opencodePath
        if ($oc.PSObject.Properties['instructions']) { $oc.instructions = $want }
        else { $oc | Add-Member -NotePropertyName instructions -NotePropertyValue $want }
        [System.IO.File]::WriteAllText($opencodePath, ($oc | ConvertTo-Json -Depth 20), (New-Object System.Text.UTF8Encoding($false)))
        $results.Add((New-AdeResult -Category 'Agentic' -Item '~/.config/opencode/opencode.json' -Declared 'instructions' -Actual 'added' -Verdict 'OK' -Detail "backup: $bak"))
    }
} else {
    $results.Add((New-AdeResult -Category 'Agentic' -Item '~/.config/opencode/opencode.json' -Declared 'instructions' -Actual $null `
        -Verdict 'INFO' -Detail 'opencode not configured on this machine; nothing to merge'))
}

# ── 5. Tool configs ─────────────────────────────────────────────────────────
if (-not $SkipToolConfigs) {
    $claudeSettings = Join-Path $userHome '.claude/settings.json'
    $template       = Join-Path $repoRoot 'templates/agentic/claude/settings.json'
    if (Test-Path -LiteralPath $claudeSettings) {
        # Merge, never replace: the live file may carry plugin state this
        # template does not know about.
        $liveJson = Get-Content -LiteralPath $claudeSettings -Raw -Encoding UTF8 | ConvertFrom-Json
        $tmplJson = Get-Content -LiteralPath $template       -Raw -Encoding UTF8 | ConvertFrom-Json
        $before   = $liveJson | ConvertTo-Json -Depth 20
        $after    = (Merge-AdeJson -Base $liveJson -Fragment $tmplJson) | ConvertTo-Json -Depth 20
        if ($before -eq $after) {
            $results.Add((New-AdeResult -Category 'Config' -Item '~/.claude/settings.json' -Declared 'merged' -Actual 'already merged' -Verdict 'OK'))
        } elseif ($PSCmdlet.ShouldProcess($claudeSettings, 'merge template')) {
            $bak = Backup-AdeFile -Path $claudeSettings
            [System.IO.File]::WriteAllText($claudeSettings, $after, (New-Object System.Text.UTF8Encoding($false)))
            $results.Add((New-AdeResult -Category 'Config' -Item '~/.claude/settings.json' -Declared 'merged' -Actual 'merged' -Verdict 'OK' -Detail "backup: $bak"))
        }
    } else {
        $results.Add((Set-AdeTextFile -Category 'Config' -Path $claudeSettings -Label '~/.claude/settings.json' `
            -Content (Get-Content -LiteralPath $template -Raw)))
    }

    # Codex and opencode ship templates only — the live files are half
    # machine-generated and merging them blind would do more harm than good.
    foreach ($t in @(
        @{ Template = 'templates/agentic/codex/config.toml.template';      Live = '~/.codex/config.toml' }
        @{ Template = 'templates/agentic/opencode/opencode.json.template'; Live = '~/.config/opencode/opencode.json' }
    )) {
        $results.Add((New-AdeResult -Category 'Config' -Item $t.Live -Declared 'manual merge' -Actual $null `
            -Verdict 'MANUAL' -Detail "merge $($t.Template) by hand; the live file is half machine-generated"))
    }
}

Write-Warning 'If you (re)install Herdr, do it AFTER this script — its installer overwrites agent hook files.'
Write-Warning '若要（重新）安裝 Herdr，請在本腳本之後執行 —— 它的安裝程式會覆蓋 agent hook 檔案。'

exit ($results | Write-AdeReport -Quiet:$Quiet)
