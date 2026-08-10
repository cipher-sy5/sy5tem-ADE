# Registry assets

⚠️ **Every file here writes to `HKEY_LOCAL_MACHINE`.** That means: all users on
the machine, elevation required, and no per-user opt-out. Read the file before
you run it.

⚠️ **這裡每一個檔案都寫入 `HKEY_LOCAL_MACHINE`** —— 影響機器上所有使用者、
需要系統管理員權限、沒有單一使用者退出的餘地。執行前請先讀過檔案內容。

All files are **UTF-16LE with a BOM and CRLF line endings**. `regedit` silently
rejects `.reg` files that lost their BOM, which is why `.gitattributes` marks
`*.reg` as `-text` so Git never normalises them.

| File | Effect |
|---|---|
| `remove-home-from-navigation-pane.reg` | Hides **常用/Home** from the File Explorer navigation pane |
| `restore-home-in-navigation-pane.reg` | Undo: sets `HiddenByDefault` back to `0` |
| `remove-gallery-from-navigation-pane.reg` | Hides **媒體庫/Gallery** from the navigation pane |
| `restore-gallery-in-navigation-pane.reg` | Undo: `HiddenByDefault` back to `0` **and** removes the `Policies\NonEnum` value |
| `enable-long-paths.reg` | `LongPathsEnabled = 1` — lifts the 260-character `MAX_PATH` limit for apps that opt in |
| `disable-long-paths.reg` | Undo: back to `0` (the Windows default) |

## Known asymmetry / 已知的不對稱

The two "remove" files are **not** structurally the same, and this is inherited
from where they came from — it is recorded rather than silently "fixed":

- **Home** writes one key only:
  `…\Explorer\Desktop\NameSpace\{f874310e-…}` → `HiddenByDefault = 1`
- **Gallery** writes that key *and* a second one:
  `…\Policies\NonEnum` → `"{e88865ea-…}" = 1`

The restore files mirror each original exactly, which is why the Gallery undo
has an extra `"{e88865ea-…}"=-` line (`=-` deletes a value) and the Home undo
does not.

## Impermanence / 效果不是永久的

`Explorer\Desktop\NameSpace` entries get rebuilt by Windows feature updates. If
Home or Gallery reappears after an update, re-apply — that is expected, not a
failure of the file.

## Restore first, not after

`scripts/windows/Set-SystemTweaks.ps1` exports the current value of every key it
touches into `_backup/<timestamp>/` before writing, and emits a generated
`Undo-<timestamp>.reg`. The hand-written restore files above cover the case
where the tweaks were applied by double-clicking rather than through the script.
