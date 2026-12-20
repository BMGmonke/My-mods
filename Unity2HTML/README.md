# Unity2HTML

A Unity APK analysis, asset/script recovery, and browser-reconstruction CLI.

## Planned pipeline

1. Inspect and safely extract APK contents.
2. Detect Unity version and Mono/IL2CPP backend.
3. Recover assets, managed assemblies, and IL2CPP metadata/native libraries.
4. Reconstruct scenes, materials, meshes, animation, and script relationships where recoverable.
5. Export a browser runtime and HTML entry point where conversion is feasible.

**Reality check:** APK-only recovery is incomplete by nature. IL2CPP does not preserve original C# source, and a playable HTML5 rebuild requires game-specific reconstruction. The tool must report unsupported features rather than silently pretending they were converted.

## Layout

- `core/` APK parsing and Unity detection
- `runtime/` browser-side runtime
- `exporters/` HTML and asset exporters
- `templates/` generated project templates
- `tools/` external-tool adapters
- `tests/` fixtures and tests

## Status

Early development. No claim of universal APK-to-HTML conversion.
