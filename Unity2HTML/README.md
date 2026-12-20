# Unity2HTML

Unity2HTML is an APK-only Unity inspection and recovery workspace with a **localhost browser panel**. Start the panel, import an APK from your browser, launch optional recovery stages, and browse the extracted assets and report.

> **Important:** this is not a one-click APK-to-playable-HTML converter. Recovering assets and code is only the start; gameplay, physics, rendering, input, and platform services still need a game-specific browser implementation.

## Requirements

- Python 3.10+
- No third-party Python dependencies for the core pipeline
- Optional: ILSpy `ilspycmd` for Mono assembly decompilation
- Optional: Cpp2IL for IL2CPP DLL/IL recovery
- Optional: compatible AssetRipper CLI for Unity-project export

## Start the localhost panel

From this directory:

```bash
python -m unity2html.server
```

Then open **http://127.0.0.1:8765** on the same device. Choose an APK, select optional recovery stages, and tap **Import and analyze APK**. Upload progress, job logs, and a link to the asset gallery appear in the panel.

You can also install the package and run:

```bash
python -m pip install .
unity2html-panel
```

The server binds to `127.0.0.1` only and does not expose the panel to your network. Default upload limit is 2 GiB. Configure it with `UNITY2HTML_MAX_UPLOAD` (bytes), or change the port with `UNITY2HTML_PORT`.

Jobs are written under `unity2html-work/` in the directory where the server is started. Keep the server running while imports are processing. Stop it with Ctrl+C.

## Command-line mode

```bash
python -m unity2html /path/to/game.apk -o converted-project
```

## Optional recovery stages

The panel offers checkboxes for these stages. The same options are available on the command line.

### Mono decompilation

```bash
unity2html game.apk -o output --decompile-mono
```

This calls `ilspycmd -p -o <output-dir> <assembly.dll>` for each collected managed assembly. Install ILSpy's .NET tool first and ensure `ilspycmd` is on PATH. Set a custom executable with `--ilspycmd /path/to/ilspycmd`.

Decompilation is approximate and applies to Mono/.NET assemblies, not IL2CPP native code.

### IL2CPP reconstruction

```bash
unity2html game.apk -o output --recover-il2cpp
```

This invokes Cpp2IL with the APK path and its DLL/IL recovery output format. Set the executable with `--cpp2il /path/to/Cpp2IL`. Cpp2IL CLI options and output formats vary by release; check that build's `--list-output-formats` and `--help`. Direct APK support depends on the installed version and package format.

### Unity asset export

```bash
unity2html game.apk -o output --export-unity-project
```

This invokes an AssetRipper CLI build supporting `--cli --input <path> --output <path> --mode Unity`. Interfaces vary across distributions; check the installed build's help first. Set its executable with `--assetripper /path/to/AssetRipper`.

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

GitHub Actions also compiles the package and runs tests on Python 3.10–3.13.

## Rebuild roadmap

A playable HTML5 rebuild remains a separate, game-specific stage: decode Unity serialized files, reconstruct scenes and components, translate or reimplement gameplay behavior, then implement browser rendering and runtime behavior. Exported Unity projects and decompiled assemblies do not automatically become browser games.

## Rights

Only import APKs you own or are authorized to analyze. Respect copyright, licenses, and platform terms.
