# Unity2HTML

Unity2HTML is an APK-only Unity inspection and recovery workspace with a **localhost browser panel**. Start the panel, import an APK from your browser, launch optional recovery stages, and browse the extracted assets and report.

> **Important:** this is not a one-click APK-to-playable-HTML converter. Recovering assets and code is only the start; gameplay, physics, rendering, input, and platform services still need a game-specific browser implementation.

## Requirements

- Python 3.10+
- No third-party Python dependencies for the core pipeline
- Optional: ILSpy `ilspycmd` for Mono assembly decompilation
- Optional: Cpp2IL for IL2CPP DLL/IL recovery
- Optional: compatible AssetRipper CLI for Unity-project export
- Optional: Unity Editor with WebGL Build Support and a valid Unity license

## Automatic backend toolchain

The panel includes a **Backend toolchain** section. It detects the server OS/CPU and can download compatible official release archives for AssetRipper and Cpp2IL into:

`~/.cache/unity2html/tools/`

The installer selects assets for the detected platform, checks GitHub's SHA-256 release digest when one is published, and rejects archive paths that escape the install directory. Installed binaries are discovered automatically by the recovery pipeline. If a release has no compatible asset, the panel reports that instead of installing a mismatched build.

On Android, run the backend inside a compatible Linux ARM64 environment; Android-native Termux binaries and Linux ARM64 binaries are not interchangeable. Tool availability also does not mean every game or Unity version is supported.

## Start the localhost panel

From this directory:

```bash
python -m unity2html.server
```

Then open **http://127.0.0.1:8765** on the same device. Choose an APK, select optional recovery stages, and tap **Import and analyze APK**. Upload progress, job logs, and a link to the asset gallery appear in the panel.

To request a WebGL build from the panel, enable **Build WebGL**. AssetRipper export is required. If Unity is not on PATH, enter its executable path in the Unity Editor field. A successful build adds a **Preview WebGL game** link to the job.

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

## Import an installed Android app through Shizuku

On Android with Shizuku running and its `rish` shell integration available:

```bash
python -m unity2html --installed-package com.innersloth.spacemafia -o amongus-analysis
```

Unity2HTML queries Package Manager for the base APK and every installed split, streams each APK through `rish`, extracts it into one combined analysis tree, and deletes the temporary APK copy before moving to the next split. Set a custom rish executable with `--rish /path/to/rish`.

You can also analyze APKs already saved in one directory:

```bash
python -m unity2html ~/AmongUs-APK -o amongus-analysis
```

The directory must contain the base APK and its split APKs. They are merged in base-first order. This avoids needing a second permanent copy of the APK set, although extracted Unity assets still require disk space.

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


### WebGL build

```bash
unity2html game.apk -o output --export-unity-project --build-webgl
```

Set a custom editor with `--unity-editor /path/to/Unity` or `UNITY2HTML_UNITY_EDITOR`. The build stage searches AssetRipper output for a Unity project (`Assets/` plus `ProjectSettings/`), adds an Editor build script, and runs Unity in batch mode targeting WebGL. The player is written to `webgl-build/` and can be previewed through the localhost panel.

This does **not** magically convert APK bytecode into WebGL. It only builds if AssetRipper produces a usable Unity project with scenes and compatible assets/scripts. IL2CPP recovery is not original source code; missing scripts, unsupported packages, platform APIs, shaders, or scenes may require manual repair. Unity Editor and WebGL Build Support must be installed and properly licensed.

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
- `webgl-build/`: actual Unity WebGL player, only if the optional build succeeds
- `unity-webgl-build.log`: Unity Editor build log

## Tests

```bash
python -m unittest discover -s tests -v
```

GitHub Actions also compiles the package and runs tests on Python 3.10–3.13.

## Rebuild roadmap

A playable HTML5 rebuild remains a separate, game-specific stage: decode Unity serialized files, reconstruct scenes and components, translate or reimplement gameplay behavior, then implement browser rendering and runtime behavior. Exported Unity projects and decompiled assemblies do not automatically become browser games.

## Rights

Only import APKs you own or are authorized to analyze. Respect copyright, licenses, and platform terms.
