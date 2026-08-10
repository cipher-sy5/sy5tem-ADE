# 40 — Software

[繁體中文](../../zh-TW/windows/40-software.md) ·
[← Terminal & shell](30-terminal-shell.md) · [Next: agentic layer →](50-agentic-layer.md)

The source of truth is
[`manifest/packages.windows.jsonc`](../../../manifest/packages.windows.jsonc).
This page explains why it is shaped that way, and covers what it cannot.

```powershell
./scripts/windows/Install-Packages.ps1 -WhatIf                     # required only
./scripts/windows/Install-Packages.ps1 -State required,optional
```

## The `state` field is the whole point

The predecessor of that manifest, `軟體配置.txt`, could only express "install
this". The result: VLC, NanaZip, Cursor, Chocolatey, Docker, three VPN clients,
AnyDesk, VcXsrv, Snipaste and GitHub Desktop — **more than a dozen packages that
were never installed, pretending to be the current state for months.** In the
other direction, roughly twenty installed packages were not written down at all.

So every entry carries a state:

| state | Meaning | Is absence drift? |
|---|---|---|
| `required` | must be installed | yes (`MISSING`) |
| `optional` | install when the situation calls for it | no |
| `planned` | wanted, not installed yet | no |
| `evaluated-out` | considered and rejected | **presence** is (`CONTRADICTION`) |
| `unresolved` | the identifier itself is broken | reported only |

**When you stop using something, change its `state` and add a `reason` — do not
delete the line.** That is what makes a constantly-changing list cheap to
maintain without losing the history of decisions.

## Entries worth calling out

**Four agent CLIs are npm globals, not winget packages**:
`@anthropic-ai/claude-code`, `@openai/codex`, `@google/gemini-cli`,
`opencode-ai`. The original note said `winget install Anthropic.ClaudeCode` —
that package does exist, but it is not how this machine got it.

**Python 3.12 vs 3.14.** The original note asked for 3.14; the machine runs
3.12.10. The manifest records 3.12 as `required` and leaves 3.14 as `planned`.
Upgrading is a separate decision, not a documentation fix.

**The two Microsoft Store IDs had no names.** Resolved: `9NT1R1C2HH7J` = ChatGPT
(OpenAI); `XP8JNQFBQH6PVF` = Perplexity AI — but that second one **is not in
winget's msstore index** (`winget show` finds nothing, the DisplayCatalog API
404s), so it is marked `unresolved`: install it from the Store app, or drop the
entry.

**Those two lines in the original note used an EN DASH** (`–silent`, U+2013)
instead of `--silent`, so the silent flag never took effect. Flags are now
emitted by the script rather than typed per line, which makes that class of
error structurally impossible; a CI lint blocks EN dashes from coming back.

**Tailscale was installed and undocumented**, while the three consumer VPN
clients the original note listed were never installed. Tailscale is what
actually does the job.

## Font: Sarasa Mono TC

**Not available via winget.** Download from
<https://github.com/be5invis/Sarasa-Gothic/releases> and install at least
`SarasaMonoTC-Regular.ttf`. Licensed under SIL OFL 1.1; this repository does not
redistribute font files (`*.ttf` is git-ignored).

On this machine it is a **per-user** install, in
`%LOCALAPPDATA%\Microsoft\Windows\Fonts`, and invisible in the HKLM Fonts key —
so the drift check looks in both places. A machine-scope-only check reports a
false negative.

⚠️ The value to put in Windows Terminal is the family name **`Sarasa Mono TC`**
(with spaces), not the file name. See [30](30-terminal-shell.md).

## Visual C++ Build Tools

The original note said 「使用 C++ 的桌面開發 前三項」 — "the first three items of
the Desktop development with C++ workload". **That is not reproducible**: nobody
can tell which three, and the installer's list order changes. Expressed as a
command instead:

```powershell
winget install --exact --id Microsoft.VisualStudio.2022.BuildTools `
  --accept-package-agreements --accept-source-agreements `
  --override "--quiet --wait --norestart --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended"
```

It is `planned` in the manifest, with that string in the `install_override`
field. You need it for pip packages that compile C extensions.

Note that it overlaps with the already-installed
`BrechtSanders.WinLibs.POSIX.UCRT` (GCC) — pick one deliberately rather than
keeping both and hoping.

## Office 365 ⚠️ the most dangerous action in this repository

Full detail in
[`assets/windows/office/README.md`](../../../assets/windows/office/README.md).
Three points:

1. **`setup.exe` is not in the repository.** Get it with
   `winget install --exact --id Microsoft.OfficeDeploymentTool`.
2. **There are two configurations and they are not interchangeable.** The
   original `setting.xml` targeted `O365ProPlusRetail`; this machine runs
   `O365HomePremRetail - zh-tw`.
3. **Both carry `<RemoveMSI/>`.** Running the mismatched one is not a harmless
   no-op.

Check before you run anything:

```powershell
(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration').ProductReleaseIds
```

`Test-AdeDrift.ps1` checks this. It will **never** run `/configure` for you.

## Firefox

The two `about:config` items (`browser.translations.enable`,
`browser.translations.automaticallyPopup`) have a reproducible carrier: copy
`assets/windows/firefox/user.js` to

```
%APPDATA%\Mozilla\Firefox\Profiles\<hash>.default-release\user.js
```

**Firefox must be closed when you copy it.** Going through `about:config` by
hand is equivalent. No script does this automatically — it requires finding the
right profile directory and shutting the browser down first.
