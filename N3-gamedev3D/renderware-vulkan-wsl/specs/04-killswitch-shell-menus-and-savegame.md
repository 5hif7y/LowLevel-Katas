# Spec 04 — `SHELL.DAT` Menu Grammar (`rwID_TEXTFILE`) & Atomic CRC32 SaveGame Format

Empirical specification derived from `SHELL.DAT` (12,360 B), `BOOT.DAT` (26,645 B), `PERMDAT2.DAT` (6.18 MB), and *kill.switch* Xbox `Default.xbe` (`CGameSaveGame` / `0x140`-byte save header).

---

## 1. `SHELL.DAT` / `BOOT.DAT` Menu Text Grammar (`rwID_TEXTFILE`)

Both `pausemenu.txt` (`SHELL.DAT`: 3,110 B; `BOOT.DAT`: 14,974 B) and `levelmenu` (`SHELL.DAT`: 4,073 B) use a line-oriented plain-text DSL stored inside `0x0716` (`rwID_TEXTFILE`) chunks:

```text
# the # symbol is the comment character
# separate each surface by a blank line
# A language prefix is attached to each line
# AE_  American English
# BE_  British English
# FR_  French
# GE_  German
# SP_  Spanish
#
# -label menuname
# -choice zero default one
# -slider min default max
# -double skip a line
# -exit exit the menu
# -end end of this menu

AE_MENU1
	-menuID 2
	-menuType listMenu

	-label TRAINING SIMULATOR
	-tag 20
	-exit

	-label MIDDLE EAST
	-tag 3
```

### Directives

| Directive | Arguments | Semantics |
| :--- | :--- | :--- |
| `# ...` | free text | Line comment (ignored) |
| `<LANG>_MENU<N>` | section header | Starts a localized menu definition (`AE_MENU1`, `SP_MENU1`, `AE_MENU1DEV`, `AE_MENU1DEMO`, `AE_MENUDEBUG`) |
| `-menuID` | `int` | Numeric menu identifier (`0` = pause menu, `2` = level select menu) |
| `-menuType` | `ident` | Layout engine mode (`listMenu`) |
| `-label` | `string` | Begins a new menu entry with display text |
| `-tag` | `int` | Action / mission ID dispatched on selection (`1` = Resume, `20` = Training Simulator, `3` = Middle East, etc.) |
| `-choice` | `a default b` | Multi-option toggle control |
| `-slider` | `min def max` | Numeric range slider |
| `-double` | none | Vertical spacer line |
| `-exit` | none | Closes menu when item is activated |
| `-end` | none | Terminates current menu section |

### Companion UI Textures

- **`SHELL.DAT` → `gameshell_XBOX.txd`**: `whtbar` (`32x32` PAL8 `0x2500`, accent/selection bar), `blkbar` (`32x32` PAL8 `0x2600`, menu panel backdrop).
- **`SHELL.DAT` → `copyright`**: `"TM and # 2003 Namco Hometek Inc.  All Rights Reserved."` (`#` maps to the `©` glyph in `font2_XBOX.txd`).
- **`VMMENUS.TXD` (PS2)**: `arrow` (`32x32` 4bpp), `yes` (`64x64` 8bpp), `no` (`64x64` 8bpp), `progressiveScan` (`512x512` 8bpp).

---

## 2. `PERMDAT2.DAT` Audio Bank (`rwaID_WAVEDICT`)

`PERMDAT2.DAT` (6.18 MB) encapsulates a RenderWare Audio wave dictionary (`rwaID_WAVEDICT` inside `0x0716`, source path `XBOX SoundBank`) storing Xbox ADPCM / PCM game sound effects (weapon fire, reload, footsteps, UI clicks).

---

## 3. Fixed Atomic + CRC32 SaveGame Format (`KS_SaveGameV2`)

The original 2004 PC port suffered from broken save persistence on modern Windows (writing to UAC-protected install directories without atomic commits or integrity checks). `KillSwitch_Rebuilt` resolves this with a clean-room binary save format preserving the Xbox `0x140`-byte (320-byte) fast-preview header size:

| Offset | Size | Type | Field |
| :---: | :---: | :---: | :--- |
| `0x000` | 4 | `uint32_t` | `magic` = `'KSAV'` (`0x5641534B`) |
| `0x004` | 4 | `uint32_t` | `version` = `2` |
| `0x008` | 4 | `uint32_t` | `crc32` (IEEE 802.3 CRC32 over entire struct with `crc32=0`) |
| `0x00C` | 4 | `uint32_t` | `slotIndex` |
| `0x010` | 4 | `uint32_t` | `missionIdx` (`0..19`) |
| `0x014` | 4 | `uint32_t` | `score` |
| `0x018` | 4 | `uint32_t` | `totalKills` |
| `0x01C` | 4 | `uint32_t` | `playTimeMs` |
| `0x020` | 12 | `uint16_t[6]` | UTC/local timestamp (`year, month, day, hour, min, sec`) |
| `0x02C` | 128 | `char[128]` | `missionTitle` |
| `0x0AC` | 148 | `uint8_t[148]` | Reserved (pads header to exact `0x140` = 320 bytes) |
| `0x140` | ... | `KS_SaveGameV2` | Player transform, health/armor, 4 weapon mags/reserves, cover FSM, camera mode, asset switch, enemy & pickup arrays |

### Atomic Commit Protocol
1. Write full `KS_SaveGameV2` to `<saveDir>\<slot>.ksav.tmp`.
2. `fflush()` + `fclose()`.
3. `MoveFileExA(tmp, final, MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH)` — guarantees crash-safe replacement.
4. On load, recompute CRC32 and reject any truncated or bit-flipped file before mutating game state.
