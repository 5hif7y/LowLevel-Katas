# Spec 05: RenderWare 3.5 `RpHAnim` (`0x011E`), `RpSkin` (`0x0116`), `ANIM_CAT` & `BOOT.DAT` Menus

Reverse-engineered binary specifications for skeletal hierarchy, linear-blend vertex skinning, compressed `RtCompressedKeyFrame` animation catalogs (`heroanim.cat`, `thugenemy.cat`), bitmap fonts (`font2_XBOX.txd`), and 6-language `BOOT.DAT` menus in *kill.switch* (RenderWare 3.5).

## 1. `RpHAnim` (`0x011E`) + `FrameList` (`0x000E`)

Inside a skinned `RpClump` (`H001_run`: 53 frames / 52 bones; `V001_run`: 63 frames / 62 bones):
- `FrameList` (`0x000E`) `Struct` contains `u32 numFrames` followed by `numFrames × 56 B`:
  - `right[3]`, `up[3]`, `at[3]`, `pos[3]` (row-major 4×3 affine matrix, row 3 = translation)
  - `int32_t parentIndex` (`-1` for root), `uint32_t flags`
- Each frame has a sibling `Extension` (`0x0003`) containing `RpHAnim` (`0x011E`):
  - `u32 version` (`0x100`), `u32 nodeId`, `u32 numNodes`
  - Only the root bone has `numNodes > 0`, followed by `u32 flags`, `u32 keyFrameSize` (`36`), and `numNodes × 12 B` of `(u32 nodeId, u32 nodeIndex, u32 nodeFlags)`.
- **Important**: `HAnim` bone order is **DFS traversal order**, NOT `FrameList` array order. Always match bone `b` to its `FrameList` frame by `hanim_nodes[b].nodeId == frame_node_id[fi]`.

## 2. `RpSkin` (`0x0116`) Vertex Skinning

Inside `RpGeometry` (`0x000F`) → `Extension` (`0x0003`) → `RpSkin` (`0x0116`):

| Offset | Size | Field |
| :--- | :--- | :--- |
| `+0` | `4 B` | `u8 numBones`, `u8 numUsedBones`, `u8 maxWeights` (`4`), `u8 pad` |
| `+4` | `numUsedBones` | `usedBoneIndices[]` |
| `+4 + numUsed` | `numVerts × 4 B` | `boneIndices[numVerts][4]` (`uint8_t`) |
| `+...` | `numVerts × 16 B` | `boneWeights[numVerts][4]` (`float[4]`) |
| `+...` | `numBones × 64 B` | `invBoneToSkin[numBones]` (row-major `4×4` float, col 3 forced to `[0,0,0,1]`) |
| `+...` | `12 B` | Skin split header (`boneLimit, numGroups, numRemaps` = `0,0,0`) |

- **Verified Row-Vector Identity (`H001_run`, 52 bones)**:
  - `M_model[b] = M_local[b] * M_model[parent[b]]`
  - `max |invBoneToSkin[b] * M_rest_model[b] - I| = 0.000002`
  - Skinning matrix: `M_skin[b] = invBoneToSkin[b] * M_model[b]`
  - `v' = sum_{k=0..3} w_k * (v * M_skin[boneIdx_k])`
- Exposed in `RMPlatform6Vulkan` via `@5 RMVGetSkinInfo` and `@6 RMVApplySkinPose` (updates host-visible `VkBuffer` in place).

## 3. `ANIM_CAT` Container (`heroanim.cat` / `thugenemy.cat`)

RWS `0x0716` asset with type `"ANIM_CAT"` (`heroanim.cat`: 235 clips / 2.17 MB; `thugenemy.cat`: 228 clips / 1.95 MB):
- Outer chunk: `rwID_EXTENSION` (`0x0003`), 12-byte RW header.
- Body `+0`: `u32 version` (`2`), `u32 numAnims`.
- TOC at body `+8` (file `+20`), stride **56 bytes**:
  - `char name[48]` (null-terminated, e.g. `"H002_STANCE.ANM"`, `"H001_RUN.ANM"`)
  - `u32 offset` (relative to body `+0`, i.e., **file offset `offset + 12`**)
  - `u32 size` (full byte span including `0x001B` chunk header and 24-byte compression footer)

## 4. `rwID_HANIMANIMATION` (`0x001B`) — `RtCompressedKeyFrame` (`type_id == 2`)

- Chunk header (12 B) + Anim header (20 B): `u32 version (0x100)`, `u32 typeId (2)`, `u32 numKeyframes`, `u32 flags`, `float duration`.
- Keyframes at `+32`, **22 bytes each** on disk:
  - `float time` (4 B)
  - `uint16_t q[4]` (8 B — compressed quaternion `(x, y, z, w)`)
  - `uint16_t t[3]` (6 B — compressed translation `(x, y, z)`)
  - `uint32_t prevFrame` (4 B — byte offset in **24-byte** in-memory structs; `prevIdx = prevFrame / 24`)
- **8-byte `chunkSize` Quirk**: RenderWare 3.5 writes `chunkSize = 20 + numKeyframes * 22 + 16`, omitting 8 bytes of the 24-byte footer; the full **24-byte footer** `float offset[3], float scale[3]` sits at `[32 + numKeyframes * 22 .. size]` (exact match with `ANIM_CAT` TOC `size`).
- **16-bit Half-Float Decompression** (`0x7800 -> +1.0f`, `0xF800 -> -1.0f`):
  ```c
  float decompress_f16(uint16_t u) {
      if ((u & 0x7FFFu) == 0u) return 0.0f;
      uint32_t bits = ((uint32_t)(u & 0x8000u) << 16) | ((((uint32_t)(u & 0x7FFFu)) + 0x38000u) << 12);
      float f; memcpy(&f, &bits, 4); return f;
  }
  // Translation: pos[c] = decompress_f16(t[c]) * scale[c] + offset[c]
  ```
- **Bone Recovery**: Keyframes `0..numBones-1` correspond to bones `0..numBones-1` at `t = 0`; for `i >= numBones`, `bone[i] = bone[prevFrame / 24]`.

## 5. `font2_XBOX.txd` Bitmap Font & `BOOT.DAT` Multi-Language Menus

- **`font2_XBOX.txd`** (Xbox `PAL4` `0x4500`, 128-byte padded palette + Morton swizzle):
  - `hudnum` (`128×128`): `4×4` grid of `32×32` cells for digits `'0'..'9'`.
  - `falpha` (`512×512`): `8×8` grid of `64×64` cells alternating uppercase/lowercase (`'A'=0, 'a'=1, 'B'=2, 'b'=3, ...`).
  - `fpunc` (`256×256`): `4×4` grid of `64×64` cells for punctuation.
- **`BOOT.DAT` `pausemenu.txt` (14,974 B)** & **`SHELL.DAT` `levelmenu.txt` (4,073 B)**:
  - Full screen graph: `AE_MAIN` (`-menuID 3`), `AE_DIFF` (`11`), `AE_MENU1` (`2` campaigns / `0` pause), `AE_MENUDEBUG` (`4` all 20+ missions), `AE_OPTION` (`1`), `AE_CONTROL` (`5`), `AE_VIDEO` (`6`), `AE_AUDIO` (`7`), `AE_PAUSEDB` (`8`), `AE_SURE` (`9`), `AE_LANG` (`12`).
  - Embedded 6-language tags (`-usa`, `-eng`, `-fra`, `-ger`, `-ita`, `-esp`) apply both to `-label` and `-choice` lines (note: some retail lines omit the closing `"` quote).
