# Roblox Genesis Lab

A Roblox-native Sega Genesis / Mega Drive emulator experiment. Video output uses Roblox GUI instances only; it does not use MeshParts or mesh APIs. ROM conversion runs locally in the browser.

## Build a complete Studio place

1. Open the [Genesis ROM converter](https://bmgmonke.github.io/My-mods/rom-converter/).
2. Select the supplied `SONIC1Rom.rbxmx.xml` (or a local `.bin` / `.gen` ROM).
3. Click **Inspect ROM**.
4. Click **Build full Studio place (.rbxlx)** and download `SONIC1.rbxlx`.
5. Open `SONIC1.rbxlx` directly in Roblox Studio. It contains the ROM ModuleScripts under `ReplicatedStorage.GenesisROM`, emulator modules under `ReplicatedStorage.Genesis`, and both LocalScripts under `StarterPlayer.StarterPlayerScripts`.
6. If a binary `.rbxl` is required, use Studio's Save to File option after opening the `.rbxlx`.

The browser builds the place locally; the ROM bytes are not uploaded. The place builder retrieves emulator source files from this repository.

## Emulator modules

- `Bus.lua`: 24-bit address bus, cartridge reads, mirrored 64 KB work RAM, VDP ports, basic Z80 RAM/bus-request/reset registers, and a three-button controller port 1 implementation.
- `Cartridge.lua`: loads the generated manifest and numbered chunk ModuleScripts.
- `M68K.lua`: partial Motorola 68000 interpreter; not a complete or validated 68000.
- `VDP.lua`: VRAM/CRAM/VSRAM, register/data ports, initial 68000-to-VDP, fill, and VRAM-copy DMA paths, plus a basic VBlank interrupt signal.
- `Renderer.lua`: 4bpp tile decoding, Plane A/B, sprite composition, tile attributes, and full-screen horizontal/vertical scrolling.
- `Video.lua`: GUI framebuffer output.
- `GenesisControls.client.lua`: touch D-pad, A/B/C, Start, and keyboard input.
- `GenesisClient.client.lua`: client-side ROM loading, CPU/VDP setup, execution loop, and GUI rendering.

## Compatibility status

**Sonic 1 is not confirmed to boot.** The CPU is incomplete and has not passed a full 68000 conformance suite. The emulator also lacks the Z80 subsystem, sound chips, VDP FIFO and precise DMA/interrupt timing, window-plane composition, sprite collision/overflow behavior, and accurate clock synchronization. Unsupported CPU instructions stop the client runner and show an error.

The project is an early integration milestone, not yet a fully compatible Genesis emulator. Keep ROM data local to your own Studio place. This repository does not include ROMs or game assets.
