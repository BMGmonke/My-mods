# Unity2HTML

Unity2HTML is an APK-only Unity inspection and recovery workspace. It extracts APK contents safely, detects common Unity Mono/IL2CPP layouts, inventories loose assets, collects script-recovery inputs, and can optionally launch external recovery tools.

> **Important:** this is not a one-click APK-to-playable-HTML converter. Unity APKs contain engine-specific serialized data and compiled code. Recovering assets and C#-like code is only the start; gameplay, physics, rendering, input, and platform services still need a game-specific browser implementation.

## Requirements

- Python 3.10+
- No third-party Python dependencies for the core pipeline
- Optional: ILSpy `ilspycmd` for Mono assembly decompilation
- Optional: Cpp2IL for IL2CPP DLL/IL recovery
- Optional: an AssetRipper CLI distribution supporting `--cli --input --output --mode`

## Run

```bash
python -m unity2html /path/to/game.apk -o converted-project
```

Or install the package with `python -m pip install .`, then run `unity2html /path/to/game.apk -o converted-project`.

## Optional recovery stages

### Mono decompilation

```bash
unity2html game.apk -o output --decompile-mono
```

This calls `ilspycmd -p -o <output-dir> <assembly.dll>` for each collected managed assembly. Install ILSpy's .NET tool first and ensure `ilspycmd` is on PATH. Set a custom executable with `--ilspycmd /path/to/ilspycmd`.

Decompilation is approximate: names, comments, original project layout, and some source-level constructs may not be recoverable. This applies to Mono/.NET assemblies, not IL2CPP native code.

### IL2CPP reconstruction

```bash
unity2html game.apk -o output --recover-il2cpp
```

This invokes Cpp2IL with the APK path and its current DLL/IL recovery output format. Set the executable with `--cpp2il /path/to/Cpp2IL`. Cpp2IL's CLI and output formats vary by release; if the selected output format is unavailable, inspect that build's `--list-output-formats` and `--help`. Direct APK support depends on the Cpp2IL version and package format.

Recovered assemblies are reconstructed outputs, not the original Unity source project. Method bodies and names may be incomplete or approximate.

### Unity asset export

```bash
unity2html game.apk -o output --export-unity-project
```

This invokes an AssetRipper CLI build supporting `--cli --input <path> --output <path> --mode Unity`. AssetRipper distributions/releases can expose different interfaces; check the installed build's help first. Set its executable with `--assetripper /path/to/AssetRipper`.

The exporter receives the extracted APK directory and writes to `output/assetripper-export`. Export may fail for unsupported Unity versions, incomplete APK data, or incompatible tool builds; captured output is recorded in `report.json`.

### Combine stages

```bash
unity2html game.apk -o output --decompile-mono --export-unity-project
unity2html game.apk -o output --recover-il2cpp --export-unity-project
```

Choose the script-recovery option matching the detected backend.

## Output layout

- `apk/`: extracted APK contents
- `recovered/scripts/`: copied Mono assemblies or IL2CPP metadata/native inputs
- `recovered/csharp/`: ILSpy project output
- `recovered/cpp2il/`: Cpp2IL output
- `assetripper-export/`: reconstructed Unity project
- `report.json`: detection, inventory, and external-tool results
- `web/index.html`: browser asset gallery and analysis report

## Tests

```bash
python -m unittest discover -s tests -v
```

## Rebuild roadmap

A playable HTML5 rebuild remains a separate, game-specific stage: decode Unity serialized files, reconstruct scenes and components, translate or reimplement gameplay behavior, then implement browser rendering and runtime behavior. Exported Unity projects and decompiled assemblies do not automatically become browser games.

## Rights

Only inspect APKs you own or are authorized to analyze. Respect copyright, licenses, and platform terms.
