# Roblox Genesis Lab

A Roblox-native Sega Genesis / Mega Drive emulator experiment. Video output uses Roblox GUI instances only; it does not use MeshParts or mesh APIs. ROM conversion runs locally in the browser.

## Current code

- `tools/rom-inspector.html`: inspects a local ROM and builds one `SONIC1Rom.rbxmx` containing the ROM chunks, manifest, seven emulator ModuleScripts, and two client-context Scripts. ROM bytes are escaped into binary-safe Luau strings; the ROM is not uploaded.
- `Bus.lua`: 24-bit address bus, cartridge reads, mirrored 64 KB work RAM, VDP ports, basic Z80 RAM/bus-request/reset registers, and a three-button controller port 1 implementation.
- `Cartridge.lua`: loads the generated manifest and chunk ModuleScripts.
- `M68K.lua`: partial Motorola 68000 interpreter. It is not a complete or validated 68000.
- `VDP.lua`: VRAM/CRAM/VSRAM, register/data ports, initial 68000-to-VDP, fill, and VRAM-copy DMA paths, plus a basic VBlank interrupt signal.
- `Renderer.lua`: 4bpp tile decoding, Plane A/B, sprite composition, tile attributes, and full-screen horizontal/vertical scrolling.
- `Video.lua`: GUI framebuffer output.
- `GenesisControls.client.lua`: touch D-pad, A/B/C, Start, and keyboard input.
- `GenesisClient.client.lua`: client-side ROM loading, CPU/VDP setup, execution loop, and GUI rendering.
- `tests/M68K.smoke.lua` and `tests/VDP.smoke.lua`: small CPU and VDP/DMA smoke tests to run in Studio.

## Honest compatibility status

**Sonic 1 is not confirmed to boot.** The CPU is still incomplete and has not passed a full 68000 conformance suite. The emulator also lacks the Z80 subsystem, sound chips, VDP FIFO and precise DMA/interrupt timing, window-plane composition, sprite collision/overflow behavior, and accurate clock synchronization. The current renderer and CPU loop are an integration milestone, not proof of compatibility. Unsupported CPU instructions stop the client runner and show an error.

## One-file Studio setup

1. Open the ROM converter and choose your local Genesis ROM.
2. Click **Inspect ROM**, then **Build SONIC1Rom.rbxmx**.
3. Import the resulting model and put the `SONIC1Rom` folder in `ReplicatedStorage`.
4. Expand `SONIC1Rom/Runtime`. Move `GenesisClient` and `GenesisControls` (the two LocalScripts) into `StarterPlayer/StarterPlayerScripts`.
5. Start a Studio play test. The client runner loads the ROM and displays the first unsupported instruction or runtime error.

Roblox does not execute LocalScripts or ModuleScripts merely because they are inside ReplicatedStorage. The two LocalScripts must be placed in StarterPlayerScripts. Keep ROM data local to your own Studio place. This repository does not include ROMs or game assets.
