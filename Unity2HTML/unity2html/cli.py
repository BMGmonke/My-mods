from __future__ import annotations

import argparse
import json
from pathlib import Path

from . import __version__
from .apk import extract_apk, extract_apk_set, extract_installed_package, sha256
from .assets import inventory
from .detect import detect
from .export import write_html_project
from .tools import build_webgl, decompile_mono, export_unity_project, recover_il2cpp, recover_scripts


def main() -> int:
    parser = argparse.ArgumentParser(
        prog="unity2html",
        description="Inspect a Unity APK and orchestrate asset/script recovery.",
    )
    parser.add_argument("apk", nargs="?", help="Input APK path or directory containing base.apk and split APKs")
    parser.add_argument("--installed-package", help="Import an installed Android app through Shizuku (e.g. com.innersloth.spacemafia)")
    parser.add_argument("--rish", default=None, help="Path to Shizuku rish (defaults to ~/rish or PATH)")
    parser.add_argument("-o", "--output", default="unity2html-output")
    parser.add_argument("--max-uncompressed-gb", type=float, default=16)
    parser.add_argument("--assetripper", default="AssetRipper",
                        help="AssetRipper executable name or path (CLI build supporting --cli -i -o)")
    parser.add_argument("--export-unity-project", action="store_true",
                        help="Run AssetRipper to export a reconstructed Unity project")
    parser.add_argument("--decompile-mono", action="store_true",
                        help="Run ilspycmd on recovered Mono assemblies (requires ilspycmd)")
    parser.add_argument("--ilspycmd", default="ilspycmd",
                        help="ilspycmd executable name or path")
    parser.add_argument("--recover-il2cpp", action="store_true",
                        help="Run Cpp2IL DLL/IL recovery on a supported APK (requires Cpp2IL)")
    parser.add_argument("--cpp2il", default="Cpp2IL",
                        help="Cpp2IL executable name or path")
    parser.add_argument("--build-webgl", action="store_true",
                        help="Build exported Unity project as WebGL (requires Unity Editor + WebGL module)")
    parser.add_argument("--unity-editor", default=None, help="Unity Editor executable/path")
    args = parser.parse_args()

    if bool(args.apk) == bool(args.installed_package):
        parser.error("Supply either an APK path/directory OR --installed-package, not both.")
    apk = Path(args.apk).expanduser().resolve() if args.apk else None
    output = Path(args.output).expanduser().resolve()
    if apk and not apk.exists():
        parser.error(f"APK input not found: {apk}")

    extracted = output / "apk"
    print(f"Unity2HTML {__version__}")
    print("[1/6] Extracting APK safely…")
    try:
        if args.installed_package:
            source_names = extract_installed_package(
                args.installed_package, extracted, args.max_uncompressed_gb, args.rish)
            input_name = args.installed_package
            input_hash = None
        elif apk.is_dir():
            apk_files = sorted(apk.glob("*.apk"), key=lambda item: (item.name != "base.apk", item.name))
            if not apk_files:
                parser.error(f"No .apk files found in directory: {apk}")
            source_names = extract_apk_set(apk_files, extracted, args.max_uncompressed_gb)
            input_name = apk.name
            input_hash = None
        else:
            source_names = extract_apk_set([apk], extracted, args.max_uncompressed_gb)
            input_name = apk.name
            input_hash = sha256(apk)
    except (ValueError, OSError) as exc:
        parser.error(str(exc))

    print("[2/6] Detecting Unity version and scripting backend…")
    detected = detect(extracted)
    print("[3/6] Inventorying recoverable assets…")
    assets = inventory(extracted)
    print("[4/6] Collecting script recovery inputs…")
    scripts = recover_scripts(extracted, output / "recovered" / "scripts", detected["backend"])

    decompilation = None
    if args.decompile_mono:
        if detected["backend"] != "Mono":
            decompilation = {"skipped": True, "reason": "Input was not detected as a Mono build."}
        else:
            print("[5/6] Decompiling Mono assemblies with ILSpy…")
            decompilation = decompile_mono(scripts.get("assemblies_copied", []),
                                           output / "recovered" / "csharp", args.ilspycmd)

    il2cpp_recovery = None
    if args.recover_il2cpp:
        if detected["backend"] != "IL2CPP":
            il2cpp_recovery = {"skipped": True, "reason": "Input was not detected as an IL2CPP build."}
        else:
            print("[5/6] Reconstructing IL2CPP assemblies with Cpp2IL…")
            if apk and apk.is_file():
                il2cpp_recovery = recover_il2cpp(apk, output / "recovered" / "cpp2il", args.cpp2il)
            else:
                il2cpp_recovery = {"skipped": True,
                    "reason": "Multi-APK/Shizuku input was combined for analysis. Cpp2IL direct APK mode requires a single APK; use the extracted metadata and native libraries with a compatible manual Cpp2IL workflow."}

    asset_export = None
    if args.export_unity_project or args.build_webgl:
        print("[6/6] Exporting reconstructed Unity project with AssetRipper…")
        asset_export = export_unity_project(extracted, output / "assetripper-export", args.assetripper)

    webgl_build = None
    if args.build_webgl:
        import os
        editor = args.unity_editor or os.environ.get("UNITY2HTML_UNITY_EDITOR", "Unity")
        print("[WebGL] Building reconstructed Unity project…")
        webgl_build = build_webgl(output / "assetripper-export", output / "webgl-build", editor)
        print("[WebGL] " + ("Build succeeded." if webgl_build.get("success") else webgl_build.get("error", "Build failed.")))

    report = {
        "tool": "Unity2HTML", "version": __version__, "input_apk": input_name,
        "source_files": source_names, "apk_sha256": input_hash, "detection": detected, "assets": assets,
        "script_recovery": scripts, "mono_decompilation": decompilation,
        "il2cpp_recovery": il2cpp_recovery, "assetripper_export": asset_export, "webgl_build": webgl_build,
        "conversion": {
            "status": "webgl-ready" if webgl_build and webgl_build.get("success") else "recovery-workspace",
            "playable_html5": bool(webgl_build and webgl_build.get("success")),
            "reason": ("Unity produced a WebGL player." if webgl_build and webgl_build.get("success") else
                       "A WebGL player was not produced. AssetRipper export, project repair, compatible scenes, "
                       "scripts, packages, and Unity WebGL Build Support may still be required."),
        },
    }
    output.mkdir(parents=True, exist_ok=True)
    (output / "report.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    write_html_project(output, report)

    print("Complete.")
    print(f"Unity version: {detected['unity_version'] or 'unknown'}")
    print(f"Backend: {detected['backend']}")
    print(f"Report: {output / 'report.json'}")
    print(f"HTML report: {output / 'web' / 'index.html'}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
