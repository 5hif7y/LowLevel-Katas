# Spec 02 — RenderWare 3.5 `rwID_TEXDICTIONARY` (`0x0016`) & Native Texture Formats (Xbox / PS2 / PC)

Empirical specification verified against 60+ textures decoded from *kill.switch* (`hudv5_XBOX.txd`, `sights_XBOX.txd`, `font2_XBOX.txd`, `gameshell_XBOX.txd`, `hero_Tan_XBOX`, `thugenemy_XBOX`, `VMMENUS.TXD`).

---

## 1. Container Structure (`0x0016`)

```
rwID_TEXDICTIONARY (0x0016)
├── rwID_STRUCT (0x0001)      uint16_t texCount; uint16_t deviceId;
├── rwID_TEXNATIVE (0x0015)   [0 .. texCount - 1]
└── rwID_EXTENSION (0x0003)   (typically empty, 0 bytes)
```

---

## 2. Xbox Native Texture (`platId = 5`)

Inside `rwID_TEXNATIVE (0x0015)` → `rwID_STRUCT (0x0001)` (92-byte header):

| Offset | Size | Type | Field | Notes |
| :---: | :---: | :---: | :--- | :--- |
| `0x00` | 4 | `uint32_t` | `platformId` | `5` = Xbox (`rwID_PCD3D8`=8, `rwID_PCD3D9`=9) |
| `0x04` | 4 | `uint32_t` | `filterAndWrap` | Filter mode + U/V addressing |
| `0x08` | 32 | `char[32]` | `name` | Null-terminated diffuse texture name |
| `0x28` | 32 | `char[32]` | `maskName` | Optional alpha mask name |
| `0x48` | 4 | `uint32_t` | `rasterFormat` | RenderWare raster format bitflags |
| `0x4C` | 4 | `uint32_t` | `hasAlpha` | Non-zero if alpha channel is active |
| `0x50` | 2 | `uint16_t` | `width` | Power-of-two width (e.g. 32..512) |
| `0x52` | 2 | `uint16_t` | `height` | Power-of-two height |
| `0x54` | 1 | `uint8_t` | `depth` | Bits per pixel (`8`, `32`) |
| `0x55` | 1 | `uint8_t` | `numLevels` | Mipmap count |
| `0x56` | 1 | `uint8_t` | `rasterType` | `4` = Texture |
| `0x57` | 1 | `uint8_t` | `compression` | `0` = uncompressed, `0x0C`=DXT1, `0x0E`=DXT3, `0x0F`=DXT5 |
| `0x58` | 4 | `uint32_t` | `dataSize` | Pixel data byte size (excluding palette) |
| `0x5C` | ... | `uint8_t[]` | `palette + pixels` | Palette (if palettized) followed by pixel bytes |

### Raster Format Flags (`rasterFormat`)

| Flag | Mask | Meaning |
| :--- | :---: | :--- |
| `rwRASTERFORMAT8888` | `0x0500` | 32-bit RGBA with alpha (`has_alpha = 1`) |
| `rwRASTERFORMAT888` | `0x0600` | 24-bit RGB (`alpha = 255`) |
| `rwRASTERFORMATPAL8` | `0x2000` | 256-color palette (**1,024 bytes**, RGBA8888) |
| `rwRASTERFORMATPAL4` | `0x4000` | 16-color palette — **CRITICAL XBOX QUIRK below!** |

### Critical Xbox `PAL4` (`0x4500` / `0x4600`) Quirk

Xbox NV2A hardware (`D3DFMT_P8`) does not support 4-bit palettized surfaces natively. RenderWare 3.5 Xbox exports `PAL4` textures (`fmt=0x4500` or `0x4600`, e.g. `wd_m4`, `health_bar5`, `HBarBlkBkg`, `hudnum`, `falpha`) with:
- `depth = 8` (8-bit indices, `w * h` bytes, Morton-swizzled)
- **Palette size = 128 bytes** (32 RGBA entries, padded from 16 entries to 128 bytes for Xbox alignment — **NOT** 64 bytes and **NOT** 1,024 bytes!)
- Palette byte order is **RGBA** (`byte0=R, byte1=G, byte2=B, byte3=A`), whereas uncompressed 32-bit (`depth=32`, `fmt=0x0500`, e.g. `hit_arrow`, `M4`, `sniper_128`) is **BGRA**!

### Xbox Morton (Z-Order) Swizzling

Uncompressed Xbox textures (`PAL8`, `PAL4`, `32bpp`) are Morton-swizzled (non-square power-of-two interleaved bit order):

```c
uint32_t morton_2d(uint32_t x, uint32_t y, uint32_t w, uint32_t h) {
    uint32_t idx = 0, bit = 1, shift = 0;
    while (bit < w || bit < h) {
        if (bit < w) { idx |= ((x & bit) ? (1u << shift) : 0u); shift++; }
        if (bit < h) { idx |= ((y & bit) ? (1u << shift) : 0u); shift++; }
        bit <<= 1;
    }
    return idx;
}
```

DXT1/3/5 (`0x0C`/`0x0E`/`0x0F`) blocks are stored linearly (4x4 blocks, not Morton-swizzled).

---

## 3. PC D3D8 / D3D9 Native Texture (`platId = 8` or `9`)

- Header is **88 bytes** (no `dataSize` field at `+0x58`).
- Each mip level is prefixed by a 4-byte `uint32_t mipSize` immediately before pixel bytes.
- Pixels are linear (`y * w + x`, no Morton swizzle).
- `PAL4` palette is 64 bytes (`16 * 4`), `PAL8` palette is 1,024 bytes (`256 * 4`).

---

## 4. PS2 Native Texture (`platformId = "PS2\0"` / `0x00325350`)

Verified on `VMMENUS.TXD` (`yes` 64x64 8bpp, `no` 64x64 8bpp, `progressiveScan` 512x512 8bpp, `arrow` 32x32 4bpp):

```
rwID_TEXNATIVE (0x0015)
├── rwID_STRUCT (0x0001)   8 bytes: "PS2\0" (4B) + filterFlags (4B)
├── rwID_STRING (0x0002)   texture name (e.g. "arrow\0")
├── rwID_STRING (0x0002)   alpha mask name (e.g. "\0")
├── rwID_STRUCT (0x0001)   Raster container:
│   ├── rwID_STRUCT (0x0001)   64-byte PS2 raster header:
│   │                          +0x00 uint32_t width
│   │                          +0x04 uint32_t height
│   │                          +0x08 uint32_t depth (4 or 8)
│   │                          +0x0C uint32_t rasterFormat (e.g. 0x22504 / 0x24504)
│   └── rwID_STRUCT (0x0001)   GS GIF transfer payload:
│                              [80B GIF header] + [pixel indices] + [80B GIF header] + [CLUT]
└── rwID_EXTENSION (0x0003)
```

### PS2 GS Pixel & CLUT Rules
- **8bpp (`depth=8`)**:
  - `pixel indices`: `w * h` bytes linear.
  - `CLUT`: 1,024 bytes (`256 * 4` RGBA), stored in **CSM1 swizzled order** — swap entries `(ci & 0x18) == 0x08` (`+8`) and `(ci & 0x18) == 0x10` (`-8`).
- **4bpp (`depth=4`)**:
  - `pixel indices`: `(w * h) / 2` bytes (low nibble = even pixel, high nibble = odd pixel).
  - `CLUT`: 16 RGBA entries (linear, padded to 96 bytes in stream).
- **PS2 Alpha Range**: GS alpha is `[0 .. 128]` (where `128 = 1.0` opaque), mapped to 8-bit RGBA via `a = (a >= 128) ? 255 : (a * 2)`.
