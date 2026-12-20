# Unity2HTML

Unity2HTML is an APK-only Unity inspection and recovery workspace. It safely extracts APK contents, detects common Unity Mono/IL2CPP layouts, inventories loose assets, collects script-recovery inputs, and writes a browser-viewable report.

## Requirements

- Python 3.10+
- No third-party Python dependencies for the core pipeline

## Run from a clone

```bash
python -m unity2html /path/to/game.apk -o converted-project
```

Or install the CLI:

```bash
python -m pip install .
unity2html /path/to/game.apk -o converted-project
```

## Current pipeline

- ZIP/APK validation, CRC check, path traversal protection, and extraction-size limit
- Unity version detection where version strings are present in known data files
- Mono / IL2CPP layout heuristics
- Loose texture, audio, model, animation, shader, and serialized-file inventory
- Mono managed DLL collection for a separate decompiler
- IL2CPP metadata and native-library inventory
- JSON report and HTML report page

## Output

- `apk/`: extracted APK contents
- `recovered/scripts/`: collected Mono assemblies or IL2CPP analysis inputs
- `report.json`: detection and asset inventory
- `web/index.html`: browser-viewable report (not the original game)

## Optional external recovery tools

- **AssetRipper** can reconstruct many Unity serialized assets and project structures. Its CLI changes between releases; check the installed version's help before integrating automation.
- **ILSpy / ilspycmd** can decompile managed Mono assemblies where the required metadata is present.
- **Cpp2IL** can analyze IL2CPP binaries and metadata and may recover managed assemblies. It cannot guarantee original source recovery.

Unity2HTML deliberately inventories these inputs instead of assuming that every external tool has a stable command-line interface.

## Rebuild roadmap

A playable HTML5 rebuild is a separate, game-specific stage: decode Unity serialized files, reconstruct scenes and components, translate or reimplement gameplay behavior, then run the result on a browser runtime. A generic APK cannot be faithfully converted by extracting files alone. Current output is a recovery report and workspace, **not a playable game port**.

## Tests

```bash
python -m unittest discover -s tests -v
```

## Rights and safety

Only inspect APKs you own or are authorized to analyze. Respect copyright, licenses, and platform terms.
