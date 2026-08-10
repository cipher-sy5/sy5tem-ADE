# sy5tem-ADE

**Agentic Dev Environment** — the complete record of turning a freshly installed
Windows machine into a working agentic development environment: OS settings, the
package list, and the wiring that lets six agent CLIs share one contract file.

[繁體中文](README.zh-TW.md) · [Start here →](docs/en/windows/00-overview.md)

Linux comes later; the WSL2 Ubuntu it will target is already on the machine.

---

## ⚠️ Read this first

This is a record of how **one personal machine** is set up. It is not a general
installer.

1. **The `.reg` files under `assets/windows/registry/` write to HKLM** — every
   user on the machine, elevation required, no per-user opt-out. All four main
   ones ship with an undo (the two originals had none; the restores were written
   for this repository). The effect is **not permanent**: Windows feature
   updates rebuild those keys.
2. **The recommended execution policy is `RemoteSigned -Scope CurrentUser`**, not
   the `Unrestricted` in the original notes. Reasoning and trade-offs in
   [30-terminal-shell](docs/en/windows/30-terminal-shell.md) — including the part
   where execution policy is not a security boundary.
3. **`slmgr.vbs /ato` only acts on a key that is already injected, or a KMS host.
   This repository contains no product keys or activation tooling, and never
   will.**
4. **The single most dangerous action here is the Office `setup.exe /configure`.**
   It carries `<RemoveMSI/>`, and the original configuration targets a product
   this machine does not have. See
   [assets/windows/office/](assets/windows/office/README.md).
5. **Run `-WhatIf` first.** Every apply script supports it.

---

## What this repository is, and is not

| | sy5tem-ADE (this repo) | sy5tem-dev-flow (separate, private) |
|---|---|---|
| Owns | **How the machine gets built** | **How the toolchain gets maintained** |
| Holds | OS settings, package list, registry, terminal, agent-layer wiring | upstream commit tracking, version pin governance, upgrade verification |
| Test | "I would have to redo this after a reinstall" | "survives a new machine, but changes every week" |

The contract itself — that 18 KB `AGENTS.md` — lives in a third place: a local
git repository on OneDrive with **no remote**. This repository *references* it
and never vendors its contents.

---

## Current state

An honest table. ❌ means not built. Please do not read it as built.

| Area | State |
|---|---|
| Drift check `Test-AdeDrift.ps1` | ✅ **built and actually run**. 91 checks, read-only, no elevation; exit 0 clean / 1 drift / 2 could not run / 3 unmeasured |
| Package source of truth `manifest/packages.windows.jsonc` | ✅ 44 entries with a `state` field (required / optional / planned / evaluated-out / unresolved) |
| Optional feature + capability manifest | ✅ 4 features, 2 capabilities, including corrections to the original checklist |
| Registry / power / font / terminal manifest | ✅ 18 registry + 4 power + font + terminal + Office |
| Apply scripts (4) | 🟡 **built, `-WhatIf` verified; never run against a clean machine.** The real write paths of `Set-SystemTweaks` / `Enable-WindowsFeatures` have only been exercised here |
| Agentic deploy `Install-AgenticLayer.ps1` | 🟡 built, `-WhatIf` verified; **idempotency not yet proven by two consecutive real runs** |
| Bilingual docs | ✅ 6 pages × 2 languages, plus the Linux placeholder |
| De-identified templates | ✅ Claude / Codex / Gemini / opencode, paths parameterised |
| Secret scanning | ✅ **CI green.** gitleaks scans the full history on every push; GitHub secret scanning and push protection are both enabled on the repo |
| De-identification check | ✅ **CI green.** Machine-specific identifiers are derived at run time, never written into the checkers — so this works for a fork too |
| Version control | ✅ published at <https://github.com/cipher-sy5/sy5tem-ADE> |
| Linux | ❌ placeholder page only |

Commit identity uses GitHub's noreply address, so no real email enters the
permanent public history.

---

## The notes are not the machine

This repository exists because those two things always diverge. Measured on
2026-08-11 — and still reported by `Test-AdeDrift.ps1` today:

| Item | The notes say | The machine has |
|---|---|---|
| `LongPathsEnabled` | enabled | **0** — never applied |
| Explorer `LaunchTo` | open to 本機 (This PC) | **not set** — never applied |
| Screen-off timeout (AC) | 30 minutes | **5 minutes** |
| Windows Terminal `profiles.defaults` | 100x24 + SarasaMonoTC | **empty `{}`** — neither ever reached the file |
| Python | 3.14 | **3.12.10** |
| Optional feature "Windows 子系統 Linux 版" | enable it | **disabled, and WSL2 works anyway** — the instruction is obsolete |
| Office product | `O365ProPlusRetail` | **`O365HomePremRetail`** |
| Two msstore IDs | opaque codes, unnamed | ChatGPT and Perplexity AI (the latter is not in winget's index) |
| Two `winget install … –silent` lines | silent install | that is a U+2013 EN DASH — **the flag never took effect** |

The gap between the notes and the machine does not close by writing the notes
again. It closes with an exit code you can run once a month.

```powershell
./scripts/windows/Test-AdeDrift.ps1
```

---

## Quick start

```powershell
# 1. How far is this machine from what is declared? (read-only, no elevation)
./scripts/windows/Test-AdeDrift.ps1

# 2. What is installed but unmanaged?
./scripts/windows/Test-AdeDrift.ps1 -IncludeUndeclared

# 3. Apply step by step — look at -WhatIf for each before dropping the flag
./scripts/windows/Install-Packages.ps1       -WhatIf
./scripts/windows/Enable-WindowsFeatures.ps1 -WhatIf   # elevation to actually change
./scripts/windows/Set-SystemTweaks.ps1       -WhatIf
./scripts/windows/Set-TerminalProfile.ps1    -WhatIf
./scripts/windows/Install-AgenticLayer.ps1   -WhatIf
```

---

## Layout

```
docs/{en,zh-TW}/windows/   00 overview · 10 OS · 20 desktop · 30 terminal · 40 software · 50 agentic
docs/{en,zh-TW}/linux/     placeholder
manifest/*.windows.jsonc   source of truth (JSONC — PowerShell 7 parses it natively, no modules)
scripts/lib/               AdeCommon.psm1
scripts/windows/           Test-AdeDrift + 4 apply scripts + agentic deploy
assets/windows/            registry · terminal · office · firefox · fonts
templates/agentic/         de-identified templates + a contract snapshot
```

Why JSONC and not YAML: PowerShell 7's `ConvertFrom-Json` accepts `//` comments
and trailing commas natively. A YAML manifest would need `powershell-yaml` from
the gallery — a module the bootstrap would have to install before it could read
the manifest that says what to install.

---

## Licence

MIT — see [LICENSE](LICENSE).

**Third-party software is not covered.** This repository documents how to
install and configure it and redistributes none of it: Microsoft Windows,
Microsoft 365 and the Office Deployment Tool remain under Microsoft's terms; the
Sarasa Gothic fonts under SIL OFL 1.1; everything installed via winget or the
Store under its own licence.
