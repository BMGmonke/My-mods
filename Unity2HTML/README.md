# Unity2HTML

Unity2HTML is an APK-only Unity inspection and recovery workspace. It extracts APK contents safely, detects common Unity Mono/IL2CPP layouts, inventories loose assets, collects script-recovery inputs, and can optionally launch external recovery tools.

> **Important:** this is not a one-click APK-to-playable-HTML converter. Unity APKs contain engine-specific serialized data and compiled code. Recovering assets and C#-like code is only the start; gameplay, physics, rendering, input, and platform services still need a game-specific browser implementation.

## Requirements

- Python 3.10+
- No third-party Python dependencies for the core pipeline
- Optional: ILSpy `ilspycmd` for Mono assembly decompilation
- Optional: an AssetRipper CLI distribution supporting `--cli --input --output --mode`

## Run

From this directory:

```bash
python -m unity2html /path/to/game.apk -o converted-project
```

Or install the package:

```bash
python -m pip install .
unity2html /path/to/game.apk -o converted-project
```

## Optional recovery stages

### Mono: collect assemblies and decompile

```bash
unity2html game.apk -o output --decompile-mono
```

This calls `ilspycmd -p -o <output-dir> <assembly.dll>` for each collected managed assembly. Install ILSpy's .NET tool first and ensure `ilspycmd` is on PATH. You can specify a custom executable:

```bash
unity2html game.apk -o output --decompile-mono --ilspycmd /path/to/ilspycmd
```

Decompilation is approximate: names, comments, original project layout, and some source-level constructs may not be recoverable. This option applies to Mono/.NET assemblies, not IL2CPP native code.

### Unity assets: AssetRipper

```bash
unity2html game.apk -o output --export-unity-project
```

This invokes an AssetRipper CLI build with the documented `--cli --input <path> --output <path> --mode Unity` interface. Some AssetRipper distributions/releases expose different interfaces; check that build's help first. Specify its executable path with `--assetripper /path/to/AssetRipper`.

The exporter receives the extracted APK directory and writes to `output/assetripper-export`. Export may fail for unsupported Unity versions, incomplete APK data, or incompatible tool builds; the result and captured output are recorded in `report.json`.

### Combine both

```bash
unity2html game.apk -o output --decompile-mono --export-unity-project
```

IL2CPP builds are detected and their metadata/native binary inputs are inventoried. Unity2HTML does not currently run an IL2CPP decompiler automatically because compatible tool versions and invocation requirements vary by target build.

## Output layout

- `apk/`: extracted APK contents
- `recovered/scripts/`: copied Mono assemblies or IL2CPP analysis inputs
- `recovered/csharp/`: ILSpy project output when Mono decompilation is enabled
- `assetripper-export/`: reconstructed Unity project when AssetRipper export is enabled
- `report.json`: detection, inventory, and external-tool results
- `web/index.html`: browser-viewable report

## Current capabilities

- APK/ZIP validation, CRC checking, path traversal protection, and configurable uncompressed-size limit
- Unity version detection where version strings are present in known data files
- Mono / IL2CPP layout heuristics
- Loose texture, audio, model, animation, shader, and serialized-file inventory
- Managed DLL collection and optional ILSpy decompilation
- Optional AssetRipper Unity-project export
- IL2CPP metadata and native-library inventory
- JSON and HTML report generation

## Tests

```bash
python -m unittest discover -s tests -v
```

## Rebuild roadmap

A playable HTML5 rebuild remains a separate, game-specific stage: decode Unity serialized files, reconstruct scenes and components, translate or reimplement gameplay behavior, then implement browser rendering and runtime behavior. Exported Unity projects and decompiled assemblies do not automatically become browser games.

## Rights

Only inspect APKs you own or are authorized to analyze. Respect copyright, licenses, and platform terms.
