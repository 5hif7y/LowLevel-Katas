# Spec 03 — RenderWare 3.5 `RpClump`, `RpGeometry`, `RpWorld` & Surface Tag Grammar

Empirical specification verified against *kill.switch* `TRAINING.DAT` (`RpWorld`, 37,204 tris), `H001_run` (hero), `V001_run` (enemy soldier), `M4`/`mp5std`/`doubleshotgun`/`SniperRifle`, and `ammobox`/`health`.

---

## 1. `RpClump` (`0x0010`) & Multi-Geometry Skinned Characters

```
rwID_CLUMP (0x0010)
├── rwID_STRUCT (0x0001)        uint32_t numAtomics, numLights, numCameras
├── rwID_FRAMELIST (0x000E)     Bone / attachment frame hierarchy (e.g. "handhold")
├── rwID_GEOMETRYLIST (0x001A)
│   ├── rwID_STRUCT (0x0001)    uint32_t numGeometries
│   └── rwID_GEOMETRY (0x000F)  [0 .. numGeometries - 1]
├── rwID_ATOMIC (0x0014)        [0 .. numAtomics - 1] (frameIdx, geomIdx, flags)
└── rwID_EXTENSION (0x0003)
```

### Character Clump Layout (`H001_run`, `V001_run`)

All *kill.switch* character and weapon clumps are **standard non-native RenderWare 3.5 geometry** (`(fmt & 0x01000000) == 0`):

| Asset | Archive | Geometries | Primary `g0` | Secondary `g1..gN` | Paired TXD | Texture Names |
| :--- | :--- | :---: | :--- | :--- | :--- | :--- |
| `H001_run` | `PERMDATA.DAT` | 15 | `1,815 tris, 1,864 verts` (`Y: -0.03..18.58`) | 14 ragdoll/hitbox capsules (`14..133 tris`) | `hero_Tan_XBOX` | `body_tan` |
| `V001_run` | `PERMDAT3.DAT` | 18 | `990 tris, 660 verts` (`Y: 0.69..17.50`) | 17 ragdoll/hitbox capsules (`28..40 tris`) | `thugenemy_XBOX` | `iraqfacea`, `desertbody`, `iraqvest` |
| `M4` | `PERMDAT3.DAT` | 1 | `362 tris, 403 verts` | — | `m4_XBOX` | `M4` |
| `mp5std` | `PERMDAT3.DAT` | 1 | `319 tris, 394 verts` | — | `mp5_XBOX` | `mp5`, `mp5silencer` |
| `doubleshotgun` | `PERMDAT3.DAT` | 1 | `183 tris, 192 verts` | — | `doubleshotgun_XBox` | `MP44`, `MP44wood` |
| `SniperRifle` | `PERMDAT3.DAT` | 1 | `344 tris, 392 verts` | — | `sniperrifle_XBOX` | `sniper_128` |
| `ammobox` | `PERMDATA.DAT` | 1 | `20 tris, 40 verts` | — | `pickup_XBOX` | `AmmoBox1` |
| `health` | `PERMDATA.DAT` | 1 | `30 tris, 60 verts` | — | `pickup_XBOX` | `Medkit` |

> **Rendering Note**: When rendering skinned character clumps statically (without bone-skinning `RpSkin 0x0116`), filter out secondary hitbox geometries (`geomIndex > 0` with `< 200` tris when `g0 >= 200` tris) so unposed ragdoll capsules do not cluster at the local origin.

---

## 2. `RpGeometry` (`0x000F`) Binary Struct Layout (`rwver >= 0x34000`)

Inside `rwID_GEOMETRY (0x000F)` → `rwID_STRUCT (0x0001)`:

1. `uint32_t format`:
   - `0x0001` `TRISTRIP`
   - `0x0002` `POSITIONS`
   - `0x0004` `TEXTURED` (1 UV set)
   - `0x0008` `PRELIT` (`numVerts * 4` RGBA8 vertex colors)
   - `0x0010` `NORMALS` (`numVerts * 12` float3 normals)
   - `0x0020` `LIGHT`
   - `0x0080` `TEXTURED2` (2 UV sets)
   - `0x01000000` `NATIVE` (platform-specific vertex buffer; `0` in all *kill.switch* clumps)
   - `(format >> 16) & 0xFF`: explicit UV set count (`numTexSets`)
2. `uint32_t numTriangles`, `uint32_t numVertices`, `uint32_t numMorphTargets`
3. Optional `PRELIT`: `numVertices * 4` bytes (RGBA8)
4. Optional `UVs`: `numTexSets * numVertices * 8` bytes (`float u, float v`)
5. `Triangles`: `numTriangles * 8` bytes — each triangle is `uint16_t v1, uint16_t v0, uint16_t matId, uint16_t v2` (**note vertex/matId word order!**)
6. `MorphTarget`:
   - `float bsphere[4]` (`x, y, z, radius`)
   - `uint32_t hasVertices`, `uint32_t hasNormals`
   - `Vertices`: `numVertices * 12` bytes (`float x, y, z`, **+Y up**)
   - `Normals`: `numVertices * 12` bytes (`float nx, ny, nz`)

---

## 3. `RpWorld` (`0x000B`) BSP Layout

- `rwID_WORLD (0x000B)`:
  - `rwID_STRUCT (0x0001)`: `worldFormat` at offset `+36` (`0x24`).
  - `rwID_MATLIST (0x0008)`: global world materials referenced by `matBase + localMatId` in each `AtomicSection`.
  - Recursive BSP tree: `rwID_PLANESECTION (0x000A)` → `rwID_ATOMICSECTION (0x0009)`.
- Each `AtomicSection` stores: `matBase`, `numTris`, `numVerts`, local `bbox`, `verts[numVerts]`, optional `prelit`, optional `uvs`, and `tris[numTris]` (`uint16_t matId, v0, v1, v2`).

---

## 4. Underscore-Delimited Surface Tag Grammar (`Default.xbe FUN_00094580`)

*kill.switch* encodes gameplay collision and cover rules directly inside RenderWare material/texture names separated by `'_'` (`0x5F`):

| Token | Bitflag | Gameplay Effect |
| :--- | :---: | :--- |
| `NoCameraCollide` | `0x0001` | `CDollyCamera` ignores this surface during TPS wall-clip raycasts |
| `NoCover` | `0x0002` | `CCoverBehavior` rejects this wall for cover snap |
| `Ladder` | `0x0004` | Climbable surface trigger |
| `Glass` / `Metal` / `Wood` / `Concrete` | `0x0008..0x0040` | Impact decal & footstep/ricochet audio selector |

Example verified in `TRAINING.DAT`: `4` `NoCover` tags and `1` `NoCameraCollide` tag.
