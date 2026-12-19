# RenderWare Studio Core — Cross-Platform Vulkan Renderer & WSL Arch Linux Port

Clean-room C11 + CMake port of RealiMation 6 Layer 1 (`RMMemory6`, `rmmaths6`, `RMGraphics6`) and a new cross-platform **Vulkan 1.0+ renderer backend** (`RMPlatform6Vulkan`), verified on both **Windows (Win32 x86 MSVC)** and **WSL2 Arch Linux (x86_64 GCC 16.2.1)** with **zero DirectX dependency on Linux**.

## Architecture

- **59-slot `rtPlatformTable` ABI (`RMPOpenPlatform`)**: Drop-in replacement for legacy `RMPlatform6D3D9.dll`, now set as the **default renderer** (`RMPlatform6Vulkan`) with automatic fallback to `RMPlatform6D3D9` on Windows (`--renderer=d3d9` or `RWSTUDIO_RENDERER=d3d9`).
- **Dynamic Vulkan Loading (`VK_NO_PROTOTYPES`)**:
  - Windows: `LoadLibraryA("vulkan-1.dll")` + `vkGetInstanceProcAddr` (works on 32-bit x86 without needing `Lib32/vulkan-1.lib`).
  - Linux: `dlopen("libvulkan.so.1")` + `dlsym` with a self-contained Vulkan 1.0 C ABI header fallback when `vulkan-headers` is not installed, plus a deterministic software rasterizer fallback when no Vulkan ICD is present.
- **Embedded SPIR-V Pipeline**: GLSL 450 shaders (`shaders/mesh.vert`, `shaders/mesh.frag`) compiled via `glslc -O` into embedded `uint32_t[]` bytecode (solid triangle-list + wireframe line-list pipelines, 112-byte push constants for MVP + directional/ambient lighting + material tint).
- **Offscreen RenderPass + Staging Readback**: Renders to `VK_FORMAT_R8G8B8A8_UNORM` + `VK_FORMAT_D32_SFLOAT` attachments and copies to a host-visible staging buffer (`GetFrameBufferBitmap`), enabling both headless Linux verification and Win32 window presentation.

## Verified Results

| Environment | Compiler / Arch | Renderer Device | Triangle Test (128x128) | `kill.switch` `TRAINING.DAT` RW 3.5 World (128x128) | CTest Result |
| :--- | :--- | :--- | :---: | :---: | :---: |
| **Windows 10/11** | MSVC 14.51 (Win32 x86, `/MT`, `/W3`) | **Radeon RX 580 Series** (Vulkan 1.3.260, `vk_active=1`) | **3528 / 16384** | **10125 / 16384** (`37,204` tris) | **89 / 89 PASS** (14.79s) |
| **WSL2 Arch Linux** | GCC 16.2.1 (Linux x86_64, `-Wall -Wextra`) | **llvmpipe / Mesa Lavapipe** (Vulkan 1.4.363, `vk_active=1`) | **3528 / 16384** | **10125 / 16384** (`37,204` tris) | **3 / 3 PASS** (0.71s) |

> **Exact pixel-count parity (`3528 / 16384` and `10125 / 16384`)** across AMD Radeon RX 580 (Windows x86 Vulkan 1.3) and Mesa Lavapipe (WSL2 Arch Linux x86_64 Vulkan 1.4) using the same embedded SPIR-V pipeline and RW 3.5 (`0x0719` / `0x000B`) binary stream parser.
> Also includes cross-platform `rws_vk_viewer` CLI (tested rendering `TRAINING.DAT` at `640x480` on Arch Linux and `800x600` on Windows RX 580 from the published `KillSwitch_Unified.rws` release).

## Building & Testing on WSL Arch Linux

```bash
# Optional: enable live Vulkan ICD on WSL2 Arch Linux (Lavapipe CPU or D3D12 Dozen):
# sudo pacman -S vulkan-headers vulkan-icd-loader vulkan-swrast

cmake -S /mnt/d/RE-estudiar/RW/Rebuild -B /tmp/rw-rebuild-linux -DCMAKE_BUILD_TYPE=Release
cmake --build /tmp/rw-rebuild-linux -j$(nproc)
ctest --test-dir /tmp/rw-rebuild-linux --output-on-failure -V
```

## Files in This Kata

- `results/wsl_arch_ctest.txt` — Full WSL2 Arch Linux CMake + GCC + CTest verification log.
- `results/windows_x86_vulkan_ctest.txt` — Full Windows x86 Vulkan RX 580 + CTest verification log.
- `shaders/mesh.vert`, `shaders/mesh.frag` — GLSL 450 vertex & fragment shaders compiled to SPIR-V.
- `specs/01-rw3-stream-and-rws-dat-container.md` — RenderWare 3.5 chunk framing & RWS `0x0716` `.DAT` container spec.
- `specs/02-rw3-txd-xbox-ps2-pc-native.md` — `rwID_TEXDICTIONARY` / `rwID_TEXNATIVE` spec (Xbox Morton + 128B PAL4, PS2 GIF + CSM1 CLUT, PC D3D8/9).
- `specs/03-rw3-clump-geometry-world-and-skin.md` — `RpClump`, `RpGeometry`, `RpWorld` BSP & underscore surface tag grammar.
- `specs/04-killswitch-shell-menus-and-savegame.md` — `SHELL.DAT` `rwID_TEXTFILE` menu grammar, `PERMDAT2.DAT` WaveDict & atomic CRC32 `0x140` save format.
- `specs/05-rw3-hanim-skin-and-anim-cat.md` — `RpHAnim` (`0x011E`), `RpSkin` (`0x0116`), `ANIM_CAT` / `RtCompressedKeyFrame` (`0x001B`), `font2_XBOX.txd` & `BOOT.DAT` 6-language menus.
