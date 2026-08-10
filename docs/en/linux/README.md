# Linux (not built yet)

[繁體中文](../../zh-TW/linux/README.md)

**Status: this is a shape, not content.** Do not read this page as "Linux is
supported".

## What already exists

The machine has one WSL2 distribution, `Ubuntu` (currently stopped). It comes
from the Store/MSIX build of `Microsoft.WSL` and needs only the
`VirtualMachinePlatform` optional feature — see
[windows/10-os-baseline.md](../windows/10-os-baseline.md).

So the Linux section has a test target waiting for it. Nothing has to be stood
up first.

## What it will look like

The layout is platform-first precisely so that adding this is an **addition**,
not a reorganisation:

- `docs/en/linux/` and `docs/zh-TW/linux/` — already here, just empty
- `manifest/*.linux.jsonc` — same shape as the Windows manifests
- `scripts/linux/*.sh` — same names and same meanings as their Windows counterparts

Bash, not pwsh. pwsh does run on Linux, but a fresh Ubuntu/WSL has bash and not
pwsh — "pwsh everywhere" makes the bootstrap depend on something that has not
been installed yet, which is the wrong way round.

## Three things worth deciding now

**Declarations are shared; mechanisms are not.** A manifest entry can carry both
a winget id and an apt package name for the same tool. Registry, powercfg, DISM,
winget, Windows Terminal and File Explorer share nothing. An explicit "N/A"
beats a silent omission.

**The CLI contract stays identical.** Linux scripts accept `--dry-run` (the
equivalent of `-WhatIf`) and `--json`, and use the same exit codes: 0 clean,
1 drift, 2 could not run, 3 something unmeasured.

**Windows scripts must never write into `\\wsl$\...`.** Permissions and metadata
get mangled. There is exactly one crossing point: an `Invoke-WslBootstrap.ps1`
whose entire body is `wsl.exe -d Ubuntu -- bash -lc '…/bootstrap.sh'`.

## The agentic layer mostly ports as-is

The AGENTS.md fan-out is nearly identical on Linux: the `.claude/CLAUDE.md`
import, the `.codex/AGENTS.md` link and the `opencode.json` `instructions` array
all work the same way. Only the link primitive differs — `ln -s` needs no
Developer Mode, so the whole Windows fallback ladder is unnecessary here.

The one thing to watch is the `statusLine` command in `.claude/settings.json`:
it currently execs `/c/Program Files/nodejs/node`, a Git-Bash-style path that
will need a platform branch.
