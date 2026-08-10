#Requires -Version 7.0
<#
.SYNOPSIS
    Everything that must be true before this repository is published.

.DESCRIPTION
    Read-only. Run it before every commit, and certainly before the first push:
    a public repository is a one-way door, and a secret that reaches it should be
    treated as leaked even if the push is later reverted.

    唯讀。每次提交前跑，第一次推送前更要跑 —— 公開是單向門，
    推上去的秘密即使事後撤回也該視為已洩漏。

    Checks:
      1. No identity-bearing strings (user profile paths, email, hostname)
      2. No secret-shaped literals
      3. .reg files still UTF-16LE with a BOM
      4. All JSONC manifests parse
      5. All Office XML parses
      6. Every PowerShell file parses
      7. docs/en and docs/zh-TW mirror each other
      8. Every relative Markdown link resolves
      9. No EN/EM dash where a hyphen was meant
     10. No unexpected binaries

    Exit 0 when everything passes, 1 otherwise.
#>
[CmdletBinding()]
param([switch]$Quiet)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'lib' 'AdeCommon.psm1') -Force

$root    = Get-AdeRepoRoot
$results = [System.Collections.Generic.List[object]]::new()
function Add-Check { param($Item, $Verdict, $Detail = '') $results.Add((New-AdeResult -Category 'Hygiene' -Item $Item -Declared 'clean' -Actual $(if ($Verdict -eq 'OK') { 'clean' } else { 'problem' }) -Verdict $Verdict -Detail $Detail)) }

# Tracked-ish file set: everything the repo would publish.
# `office365-setup/` is excluded because .gitignore excludes it — it holds the
# original Microsoft ODT binary, which stays on disk for the owner but is never
# published. Once this is a git repository, prefer `git ls-files` over this list.
$skip  = '[\\/](\.git|_backup|_local|artifacts|node_modules|office365-setup)[\\/]'
$files = Get-ChildItem $root -Recurse -File -Force |
    Where-Object { $_.FullName -notmatch $skip }

# ── 1. Identity ─────────────────────────────────────────────────────────────
# LICENSE legitimately carries the copyright holder; .gitleaks.toml carries the
# patterns it searches for. Everything else must be clean.
# Machine-specific identity is DERIVED AT RUN TIME, never written into this
# file. Two reasons, and the second is the important one:
#
#   1. Hardcoding the strings makes the checker match itself. It did — the first
#      CI run failed because this script and the workflow both listed the very
#      literals they hunt for, and exempting them by path just puts a hole in
#      the check.
#   2. A public repository that publishes "here is the hostname and address to
#      look for" has leaked exactly what it set out to protect.
#
# Derived this way, the check also works for anyone who forks this.
#
# 機器專屬的識別字串一律在執行期推導，不寫進本檔：寫死會讓檢查器命中自己，
# 而且公開倉列出「要找的主機名與地址」本身就是洩漏。
$identity = @(
    "[Cc]:[\\/]+Users[\\/]+$([regex]::Escape($env:USERNAME))\b"
    # A credential key with a value attached. Naming these fields in prose is
    # what the documentation is for; carrying one with a value is the leak.
    '"(oauthAccount|installation_id|machineID|userID|authId)"\s*:\s*"'
)
if ($env:COMPUTERNAME) { $identity += [regex]::Escape($env:COMPUTERNAME) }
$gitEmail = (& git -C $root config user.email 2>$null)
if ($gitEmail -and $gitEmail -notmatch 'users\.noreply\.github\.com') {
    $identity += [regex]::Escape($gitEmail)
}

$exempt = @(
    'LICENSE',        # legitimately carries the copyright holder
    '.gitleaks.toml', # carries the patterns it searches for
    '.gitignore'      # its whole job is to name the files that must never appear
)
$hits = foreach ($f in $files | Where-Object { $_.Name -notin $exempt -and $_.Extension -notin '.exe', '.ttf' }) {
    foreach ($rx in $identity) {
        $m = Select-String -LiteralPath $f.FullName -Pattern $rx -AllMatches -ErrorAction SilentlyContinue
        if ($m) { "$($f.FullName.Replace($root,'.')):$($m[0].LineNumber)" }
    }
}
Add-Check 'no identity-bearing strings' $(if ($hits) { 'DRIFT' } else { 'OK' }) ($hits -join '; ')

# ── 2. Secret shapes ────────────────────────────────────────────────────────
# Every pattern requires the high-entropy tail, not just the vendor prefix.
# Two reasons: a bare `sk-ant-` in prose is not a secret, and — the reason this
# was rewritten — a prefix-only pattern makes this file match itself. Exempting
# the checker would have hidden the hole instead of closing it.
#
# 每個樣式都要求真正的亂數尾段，不只是廠商前綴。前綴本身不是秘密，
# 而且只比對前綴會讓這個檔案命中自己 —— 把檢查器加進例外只是把洞藏起來。
$secretRx = 'sk-ant-[A-Za-z0-9_\-]{24,}|' +
            'sk-proj-[A-Za-z0-9_\-]{24,}|' +
            'ghp_[A-Za-z0-9]{36}|' +
            'gho_[A-Za-z0-9]{36}|' +
            'github_pat_[A-Za-z0-9_]{30,}|' +
            'AIza[0-9A-Za-z_-]{35}|' +
            'xox[baprs]-[A-Za-z0-9-]{12,}|' +
            '-----BEGIN (RSA|OPENSSH|EC|DSA|PGP) PRIVATE KEY-----'
$secretHits = foreach ($f in $files | Where-Object { $_.Name -notin $exempt -and $_.Extension -notin '.exe', '.ttf' }) {
    $m = Select-String -LiteralPath $f.FullName -Pattern $secretRx -ErrorAction SilentlyContinue
    if ($m) { "$($f.FullName.Replace($root,'.')):$($m[0].LineNumber)" }
}
Add-Check 'no secret-shaped literals' $(if ($secretHits) { 'DRIFT' } else { 'OK' }) ($secretHits -join '; ')

# ── 3. .reg encoding ────────────────────────────────────────────────────────
# A .reg file that lost its BOM is silently refused by regedit.
$bad = foreach ($f in Get-ChildItem (Join-Path $root 'assets') -Recurse -Filter *.reg -ErrorAction SilentlyContinue) {
    $b = [System.IO.File]::ReadAllBytes($f.FullName)
    if ($b.Length -lt 2 -or $b[0] -ne 0xFF -or $b[1] -ne 0xFE) { $f.Name }
}
Add-Check '.reg files are UTF-16LE with BOM' $(if ($bad) { 'DRIFT' } else { 'OK' }) ($bad -join ', ')

# ── 4. Manifests parse ──────────────────────────────────────────────────────
$badJson = foreach ($f in Get-ChildItem (Join-Path $root 'manifest') -Filter *.jsonc -ErrorAction SilentlyContinue) {
    try { $null = Get-Content $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json } catch { "$($f.Name): $($_.Exception.Message)" }
}
Add-Check 'manifests parse' $(if ($badJson) { 'DRIFT' } else { 'OK' }) ($badJson -join '; ')

# ── 5. Office XML parses ────────────────────────────────────────────────────
$badXml = foreach ($f in Get-ChildItem (Join-Path $root 'assets') -Recurse -Filter *.xml -ErrorAction SilentlyContinue) {
    try { $null = [xml](Get-Content $f.FullName -Raw) } catch { "$($f.Name): $($_.Exception.Message)" }
}
Add-Check 'Office XML parses' $(if ($badXml) { 'DRIFT' } else { 'OK' }) ($badXml -join '; ')

# ── 6. PowerShell parses ────────────────────────────────────────────────────
$badPs = foreach ($f in $files | Where-Object Extension -in '.ps1', '.psm1') {
    $e = $null; $null = [System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$e)
    if ($e) { "$($f.Name): $($e.Count) error(s)" }
}
Add-Check 'PowerShell parses' $(if ($badPs) { 'DRIFT' } else { 'OK' }) ($badPs -join '; ')

# ── 7. Bilingual trees mirror ───────────────────────────────────────────────
function Get-DocSet { param($Lang)
    Get-ChildItem (Join-Path $root "docs/$Lang") -Recurse -Filter *.md -ErrorAction SilentlyContinue |
        ForEach-Object { $_.FullName.Substring((Join-Path $root "docs/$Lang").Length).Replace('\', '/') } | Sort-Object
}
$en = @(Get-DocSet 'en'); $zh = @(Get-DocSet 'zh-TW')
$diff = Compare-Object $en $zh -ErrorAction SilentlyContinue
Add-Check 'docs/en and docs/zh-TW mirror' $(if ($diff) { 'DRIFT' } else { 'OK' }) `
    (($diff | ForEach-Object { "$($_.SideIndicator) $($_.InputObject)" }) -join '; ')

# ── 8. Relative Markdown links resolve ──────────────────────────────────────
$broken = foreach ($f in $files | Where-Object Extension -eq '.md') {
    $text = Get-Content $f.FullName -Raw
    foreach ($m in [regex]::Matches($text, '\]\((?!https?:|mailto:|#)([^)]+)\)')) {
        $target = $m.Groups[1].Value -replace '#.*$', ''
        if (-not $target) { continue }
        $resolved = Join-Path (Split-Path $f.FullName -Parent) $target
        if (-not (Test-Path -LiteralPath $resolved)) { "$($f.Name) -> $target" }
    }
}
Add-Check 'relative Markdown links resolve' $(if ($broken) { 'DRIFT' } else { 'OK' }) ($broken -join '; ')

# ── 9. EN DASH in a flag position ───────────────────────────────────────────
# `–silent` instead of `--silent` silently disables the flag. It happened in the
# predecessor file and cost two install lines.
#
# Only a dash IMMEDIATELY followed by a word counts. An em dash used as
# punctuation in a comment — like this one — is not a bug, and flagging it would
# make the check something people switch off.
#
# Written without lookaround so the identical pattern works in ripgrep and
# gitleaks, both of which use RE2 and support neither. Keeping the local check
# and CI on one pattern is the point; two patterns that drift apart is worse
# than one blunt pattern.
$dash = foreach ($f in $files | Where-Object { $_.Extension -in '.jsonc', '.ps1', '.psm1', '.yml' -and $_.Name -ne 'Test-RepoHygiene.ps1' }) {
    $m = Select-String -LiteralPath $f.FullName -Pattern '\s[–—][A-Za-z]' -ErrorAction SilentlyContinue
    if ($m) { "$($f.Name):$($m[0].LineNumber)" }
}
Add-Check 'no EN/EM dash in commands or manifests' $(if ($dash) { 'DRIFT' } else { 'OK' }) ($dash -join '; ')

# ── 10. Binaries ────────────────────────────────────────────────────────────
$bins = $files | Where-Object { $_.Extension -in '.exe', '.msi', '.msix', '.appx', '.ttf', '.otf', '.zip' -or $_.Length -gt 262144 }
Add-Check 'no unexpected binaries or large files' $(if ($bins) { 'DRIFT' } else { 'OK' }) `
    (($bins | ForEach-Object { "$($_.Name) ($([int]($_.Length/1KB)) KB)" }) -join '; ')

# ── 11. Git-ignored payloads still on disk ──────────────────────────────────
# Not a failure — a reminder. These are excluded from publication but still
# occupy the working tree, and the owner should decide what happens to them.
foreach ($p in @('office365-setup/setup.exe', '軟體配置.txt', 'AGENTS-example.md')) {
    $full = Join-Path $root $p
    if (Test-Path -LiteralPath $full) {
        $kb = [int]((Get-Item $full).Length / 1KB)
        Add-Check "legacy artefact present: $p" 'INFO' "$kb KB — excluded from publication; decide whether to archive or remove"
    }
}

exit ($results | Write-AdeReport -Quiet:$Quiet)
