# Spec 01 — RenderWare 3.5 Binary Stream & RWS `.DAT` Asset Container (`0x0719` / `0x0716`)

Empirical binary specification derived from clean-room analysis of RenderWare Studio 2.0 / RenderWare 3.5 (`0x1400FFFF`) streams (`TRAINING.DAT`, `PERMDATA.DAT`, `PERMDAT2.DAT`, `PERMDAT3.DAT`, `SHELL.DAT`, `BOOT.DAT`).

---

## 1. RenderWare 3.x 12-Byte Chunk Header

Every RenderWare binary stream (`.dff`, `.bsp`, `.txd`, `.rws`, `.dat`) is a tree of little-endian 12-byte chunk headers:

| Offset | Size | Type | Field | Notes |
| :---: | :---: | :---: | :--- | :--- |
| `0x00` | 4 | `uint32_t` | `chunkId` | Section/Chunk type identifier |
| `0x04` | 4 | `uint32_t` | `chunkSize` | Payload length in bytes (excludes this 12-byte header) |
| `0x08` | 4 | `uint32_t` | `versionStamp` | Packed RenderWare library version |

### Version Stamp Decoding (`rw_version_decode`)

```c
uint32_t rw_version_decode(uint32_t stamp) {
    if (stamp & 0xFFFF0000u) {
        return (((stamp >> 14) & 0x3FF00u) + 0x30000u) | ((stamp >> 16) & 0x3Fu);
    }
    return stamp << 8;
}
```

- `0x1400FFFF` → `0x35000` (RenderWare **3.5.0.0**, used by *kill.switch* Xbox/PS2/PC).

### Core Chunk IDs

| Chunk ID | Name | Purpose |
| :---: | :--- | :--- |
| `0x0001` | `rwID_STRUCT` | Raw binary struct payload inside a parent section |
| `0x0002` | `rwID_STRING` | Null-terminated ASCII string (4-byte aligned length) |
| `0x0003` | `rwID_EXTENSION` | Plugin extension container (e.g., `RpSkin 0x0116`, `BinMesh 0x050E`) |
| `0x0006` | `rwID_TEXTURE` | Material texture reference (contains filter/UV struct + 2x `rwID_STRING`) |
| `0x0007` | `rwID_MATERIAL` | Material RGBA color, surface props, optional `rwID_TEXTURE` |
| `0x0008` | `rwID_MATLIST` | Array of `rwID_MATERIAL` |
| `0x0009` | `rwID_ATOMICSECTION` | BSP leaf geometry inside `RpWorld` |
| `0x000A` | `rwID_PLANESECTION` | BSP split node containing two child sections |
| `0x000B` | `rwID_WORLD` | `RpWorld` level geometry + world `MatList` |
| `0x000E` | `rwID_FRAMELIST` | Hierarchy of 3D bone/node transform frames |
| `0x000F` | `rwID_GEOMETRY` | `RpGeometry` vertex/triangle/UV/normal/prelit buffer |
| `0x0010` | `rwID_CLUMP` | `RpClump` 3D model (`FrameList` + `GeometryList` + `Atomic`s) |
| `0x0014` | `rwID_ATOMIC` | Binds a `Geometry` index to a `Frame` index |
| `0x0015` | `rwID_TEXNATIVE` | Platform-native texture raster (Xbox / PS2 / PC D3D8/9) |
| `0x0016` | `rwID_TEXDICTIONARY` | Collection of `rwID_TEXNATIVE` textures (`.TXD`) |
| `0x001A` | `rwID_GEOMETRYLIST` | List of `rwID_GEOMETRY` inside a `Clump` |
| `0x0716` | `rwID_RWS_ASSET` | RenderWare Studio packed asset wrapper |
| `0x0719` | `rwID_RWS_STREAM` | RenderWare Studio stream header/metadata |

---

## 2. RWS `.DAT` / `.RWS` Asset Wrapper (`0x0716`)

A `.DAT` archive is a flat sequence of top-level RenderWare chunks, primarily `0x0716` (`rwID_RWS_ASSET`) containers:

```
+0x00  uint32_t  chunkId        = 0x00000716
+0x04  uint32_t  chunkSize      = total bytes after +0x0C
+0x08  uint32_t  versionStamp   = 0x1400FFFF
+0x0C  uint32_t  headerLen      = byte length of metadata header block
+0x10  char[]    metaStrings    = null-terminated ASCII strings within [0x10 .. 0x0C + headerLen)
+0x0C+headerLen     uint32_t[2] = 8-byte payload prefix / alignment pad
+0x0C+headerLen+8   uint8_t[]   = raw asset payload (TXD, RpClump, RpWorld, TEXTFILE, SoundBank...)
```

### Metadata Strings Layout (`metaStrings`)

Two observed layouts in *kill.switch* `.DAT` archives:

1. **Named Asset** (e.g. `H001_run`, `M4`, `levelmenu`, `hero_Tan_XBOX`):
   - `strs[0]`: Asset Name (e.g. `"H001_run"`)
   - `strs[1]`: GUID (e.g. `"{66AA0E07-2862-4307-89B7-D154DFCC1F77}"`)
   - `strs[2]`: Asset Type (`"rwID_CLUMP"`, `"rwID_TEXDICTIONARY"`, `"rwID_TEXTFILE"`, `"ANIM_CAT"`, `"rwaID_WAVEDICT"`)
   - `strs[3]`: Original build-machine source path (e.g. `"M:\\LooseCannon\\RWAssets\\Models\\Hero\\H001_run.dff"`)
2. **Unnamed / GUID-Only Asset** (e.g. `hudv5_XBOX.txd`, `sights_XBOX.txd`, `pausemenu.txt`):
   - `strs[0]`: GUID (e.g. `"{4EA33E8C-32B6-42C5-956B-E177A0EE6987}"`)
   - `strs[1]`: Asset Type (`"rwID_TEXDICTIONARY"`, `"rwID_TEXTFILE"`)
   - `strs[2]`: Source path containing the canonical filename (e.g. `"M:\\LooseCannon\\RWAssets\\hud\\hudv5_XBOX.txd"`)

> **Implementation Rule**: Asset lookup MUST scan all null-separated strings in `[+0x10 .. +0x0C + headerLen)` for both `typeFilter` and either exact asset name OR basename of the source path.

### Alignment Padding Gotcha When Concatenating Payloads

The `0x0716` payload slice `[payOff .. chunkEnd)` often contains **1–3 trailing alignment bytes** past the embedded RenderWare chunk's `12 + rootChunkSize` (for example, `H001_run` has `pay_len = 224,146` while `12 + rootChunkSize = 224,144`).

When concatenating an extracted `[TXD][RpClump]` stream in memory for a sequential RW3 parser, **always trim each extracted chunk to `12 + rd_u32(buf + 4)`**; otherwise the sequential chunk walker will misalign on the 2 trailing padding bytes and fail to see the following `RpClump`.
