# Roblox Genesis Lab

A Roblox-native Sega Genesis / Mega Drive emulator research project for homebrew and otherwise authorized test ROMs. Rendering is GUI-only; no MeshParts or mesh APIs are used.

## Current implementation
- Browser ROM inspector: checks header, size, and checksum locally.
- Bus.lua: big-endian cartridge/RAM access and initial VDP data/control port mapping.
- M68K.lua: expanded but still incomplete 68000 interpreter. Includes common MOVE forms, effective-address modes, ADD/SUB/AND/OR/EOR/CMP, immediate arithmetic/logical operations, ADDQ/SUBQ, Scc/DBcc, LEA/PEA, SWAP/EXT/MOVEM, MUL/DIV, branches, and selected stack/control instructions.
- Machine.lua: instruction-budget scheduler.
- VDP.lua: VRAM/CRAM/VSRAM storage, register writes, and data-port access.
- Renderer.lua: initial 4bpp tile decoding and Plane A/B background rendering, including palette attributes and tile flips.
- Video.lua: basic GUI framebuffer output.
- GenesisControls.client.lua: keyboard and touch input.

## Compatibility status
This is an early emulator core, NOT a game-compatible Genesis emulator yet. The 68000 opcode set is still incomplete and has not been validated against a full instruction test suite; the Z80, sprite/window rendering, scrolling modes, PSG, YM2612, DMA, interrupts, controller I/O, and accurate timing remain unimplemented. The current tile renderer is not connected to a running CPU/VDP frame loop. Unsupported opcodes raise an error. Games are not expected to boot.

Use homebrew or otherwise authorized ROMs. No commercial ROMs, game code, or game assets are included.

## Install
Copy studio/ into the matching Roblox services. Keep the Genesis folder in ReplicatedStorage and put GenesisBootstrap.server.lua in ServerScriptService.
