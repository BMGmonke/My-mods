# Roblox Genesis Lab

A Roblox-native Sega Genesis / Mega Drive emulator experiment. Output uses Roblox GUI instances only; it does not use MeshParts or mesh APIs. ROM conversion runs locally in the browser.

## Current code

- `tools/rom-inspector.html`: inspects a local ROM and exports numbered Luau ModuleScripts plus a manifest. ROM bytes are escaped into binary-safe Luau strings; no ROM is uploaded by the tool.
- `Bus.lua`: 24-bit address bus, cartridge reads, mirrored 64 KB work RAM, VDP ports, basic Z80 RAM/bus-request/reset registers, and a three-button controller port 1 implementation.
- `Cartridge.lua`: loads the generated manifest and chunk ModuleScripts.
- `M68K.lua`: partial Motorola 68000 interpreter. Includes effective-address decoding, MOVE/MOVEA/MOVEP, arithmetic/logical and BCD operations, bit instructions, shifts, EXG, CMPM, ADDX/SUBX, branches, quick arithmetic, condition instructions, MOVEM, multiply/divide, stack operations, SR/CCR transfers, and basic autovector interrupt entry. This is not a complete or validated 68000.
- `VDP.lua`: VRAM/CRAM/VSRAM, register/data ports, initial 68000-to-VDP, fill, and VRAM-copy DMA paths, plus a basic VBlank interrupt signal.
- `Renderer.lua`: 4bpp tile decoding, Plane A/B, sprite composition, tile attributes, and full-screen horizontal/vertical scrolling.
- `Video.lua`: GUI framebuffer output.
- `GenesisControls.client.lua`: touch D-pad, A/B/C, Start, and keyboard input.
- `GenesisClient.client.lua`: client-side ROM loading, CPU/VDP setup, execution loop, and GUI rendering.
- `tests/M68K.smoke.lua` and `tests/VDP.smoke.lua`: small CPU and VDP/DMA smoke tests to run in Studio.

## Honest compatibility status

**Sonic 1 is not confirmed to boot.** The CPU is still incomplete and has not passed a full 68000 conformance suite. The emulator also lacks the Z80 subsystem, sound chips, VDP FIFO and precise DMA/interrupt timing, window-plane composition, sprite collision/overflow behavior, and accurate clock synchronization. The current renderer and CPU loop are an integration milestone, not proof of compatibility. Unsupported CPU instructions will stop the client runner and show an error.

## Studio setup

1. Copy `studio/ReplicatedStorage/Genesis` into `ReplicatedStorage`.
2. Copy `studio/StarterPlayer/StarterPlayerScripts/GenesisControls.client.lua` and `GenesisClient.client.lua` into `StarterPlayerScripts`.
3. Open `tools/rom-inspector.html` in a browser, choose your local ROM, inspect it, then export the chunks.
4. Create `ReplicatedStorage/GenesisROM`. Add every exported `ROM_0001.lua`, `ROM_0002.lua`, etc. as a ModuleScript with the same name (omit `.lua`), and add `ROM_Manifest.lua` as `ROM_Manifest`.
5. Start a local Studio play test. The client runner loads the ROM and reports the first unsupported instruction or runtime error in the display status label.

Keep ROM data local to your own Studio place. This repository does not include ROMs or game assets.
