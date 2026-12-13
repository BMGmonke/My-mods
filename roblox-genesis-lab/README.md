# Roblox Genesis Lab

A Roblox-native Sega Genesis / Mega Drive emulator research project for homebrew and otherwise authorized test ROMs. Rendering is GUI-only; no MeshParts or mesh APIs are used.

## Current implementation
- Browser ROM inspector: checks header, size, and checksum locally.
- Bus.lua: big-endian cartridge reads and 24-bit address handling.
- M68K.lua: expanding Motorola 68000 interpreter subset, now including effective-address decoding for register, indirect, pre/postincrement, displacement, indexed, absolute, PC-relative, and immediate operands, plus MOVE.B/MOVE.W/MOVE.L transfers.
- Machine.lua: instruction-budget scheduler.
- VDP.lua: VRAM/CRAM/VSRAM storage, register writes, and data-port access.
- Renderer.lua: initial 4bpp tile decoding and Plane A/B background rendering, including palette attributes and tile flips.
- Video.lua: basic GUI framebuffer output.
- GenesisControls.client.lua: keyboard and touch input.

## Compatibility status
This is an early emulator core, NOT a game-compatible Genesis emulator yet. The 68000 opcode set is incomplete; the Z80, sprite/window rendering, scrolling modes, PSG, YM2612, DMA, interrupts, controller I/O, and accurate timing remain unimplemented. The current tile renderer is not yet connected to a running CPU/VDP frame loop. Unsupported opcodes raise an error. Games are not expected to boot.

Use homebrew or otherwise authorized ROMs. No commercial ROMs, game code, or game assets are included.

## Install
Copy studio/ into the matching Roblox services. Keep the Genesis folder in ReplicatedStorage and put GenesisBootstrap.server.lua in ServerScriptService.
