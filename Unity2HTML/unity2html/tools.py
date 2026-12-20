from __future__ import annotations

import shutil
import subprocess
from pathlib import Path


def available(name: str) -> str | None:
    candidate = Path(name).expanduser()
    if candidate.is_file():
        return str(candidate.resolve())
    found = shutil.which(name)
    if found:
        return found
    try:
        from .toolchain import find_executable
        return find_executable(name)
    except (ImportError, OSError):
        return None


def run_tool(command: list[str], cwd: Path | None = None, timeout: int = 1800) -> dict:
    if not command or not available(command[0]):
        return {"available": False, "command": command,
                "error": f"Executable not found: {command[0] if command else '(empty command)'}"}
    try:
        proc = subprocess.run(command, cwd=cwd, text=True, stdout=subprocess.PIPE,
                              stderr=subprocess.STDOUT, check=False, timeout=timeout)
        return {"available": True, "returncode": proc.returncode, "output": proc.stdout[-20000:]}
    except subprocess.TimeoutExpired as exc:
        output = exc.stdout or ""
        if isinstance(output, bytes):
            output = output.decode("utf-8", errors="replace")
        return {"available": True, "timed_out": True, "output": output[-20000:]}
    except OSError as exc:
        return {"available": True, "returncode": None, "error": str(exc)}


def recover_scripts(root: Path, out: Path, backend: str) -> dict:
    out.mkdir(parents=True, exist_ok=True)
    if backend == "Mono":
        assemblies = sorted(path for path in root.rglob("*.dll")
                            if "managed" in str(path).lower()
                            or path.name.lower() == "assembly-csharp.dll")
        copied = []
        for index, dll in enumerate(assemblies):
            target = out / "mono" / f"{index:04d}_{dll.name}"
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(dll, target)
            copied.append(str(target))
        return {"mode": "Mono", "assemblies_copied": copied,
                "ilspycmd_available": bool(available("ilspycmd")),
                "decompile_hint": "Run with --decompile-mono to generate C# projects when ilspycmd is installed."}

    if backend == "IL2CPP":
        metadata = sorted(root.rglob("global-metadata.dat"))
        libraries = [path for path in root.rglob("*") if path.is_file()
                     and path.name.lower() in {"libil2cpp.so", "gameassembly.dll"}]
        copied_metadata, copied_libraries = [], []
        for index, source in enumerate(metadata):
            target = out / "il2cpp" / "metadata" / f"{index:03d}_{source.name}"
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(source, target)
            copied_metadata.append(str(target))
        for index, source in enumerate(libraries):
            target = out / "il2cpp" / "native" / f"{index:03d}_{source.name}"
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(source, target)
            copied_libraries.append(str(target))
        return {"mode": "IL2CPP", "metadata": [str(path) for path in metadata],
                "native_libraries": [str(path) for path in libraries],
                "metadata_copied": copied_metadata, "native_libraries_copied": copied_libraries,
                "cpp2il_available": bool(available("Cpp2IL") or available("cpp2il")),
                "recovery_hint": "Run with --recover-il2cpp and a compatible Cpp2IL build. Recovered assemblies are reconstructed IL, not original source."}

    return {"mode": "unknown", "note": "No recognizable Mono or IL2CPP runtime was found."}


def decompile_mono(assemblies: list[str], output: Path, executable: str = "ilspycmd") -> dict:
    tool = available(executable)
    if not tool:
        return {"available": False, "error": f"Could not find {executable}"}
    results = []
    for index, assembly in enumerate(assemblies):
        source = Path(assembly)
        target = output / f"{index:04d}_{source.stem}"
        target.mkdir(parents=True, exist_ok=True)
        result = run_tool([tool, "-p", "-o", str(target), str(source)])
        result["assembly"], result["output_dir"] = str(source), str(target)
        results.append(result)
    return {"available": True, "assemblies_attempted": len(results),
            "assemblies_succeeded": sum(item.get("returncode") == 0 for item in results),
            "results": results}


def recover_il2cpp(apk: Path, output: Path, executable: str = "Cpp2IL") -> dict:
    """Run Cpp2IL's current DLL/IL recovery output against a supported APK."""
    tool = available(executable)
    if not tool:
        return {"available": False, "error": f"Could not find {executable}"}
    output.mkdir(parents=True, exist_ok=True)
    command = [tool, "--game-path", str(apk), "--output-as", "dll_il_recovery",
               "--output-to", str(output)]
    result = run_tool(command, timeout=7200)
    result["command"], result["output_dir"] = command, str(output)
    result["note"] = ("Cpp2IL CLI options/output formats vary by release. If this build rejects "
                      "--output-as dll_il_recovery, check its --list-output-formats and --help output.")
    return result


def export_unity_project(input_dir: Path, output_dir: Path, executable: str = "AssetRipper") -> dict:
    """Invoke an AssetRipper CLI distribution supporting --cli/-i/-o."""
    tool = available(executable)
    if not tool:
        return {"available": False, "error": f"Could not find {executable}"}
    output_dir.mkdir(parents=True, exist_ok=True)
    command = [tool, "--cli", "--input", str(input_dir), "--output", str(output_dir), "--mode", "Unity"]
    result = run_tool(command, timeout=7200)
    result["command"], result["output_dir"] = command, str(output_dir)
    return result



def find_unity_project(root: Path) -> Path | None:
    """Find an AssetRipper-exported Unity project by Assets and ProjectSettings."""
    candidates = [root]
    candidates.extend(path.parent for path in root.rglob("Assets") if path.is_dir())
    for candidate in candidates:
        if (candidate / "Assets").is_dir() and (candidate / "ProjectSettings").is_dir():
            return candidate.resolve()
    return None


WEBGL_BUILDER = r'''using System;
using System.IO;
using System.Linq;
using UnityEditor;
using UnityEditor.Build.Reporting;
using UnityEngine;

public static class Unity2HTMLWebGLBuilder
{
    public static void Build()
    {
        string output = Environment.GetEnvironmentVariable("UNITY2HTML_WEBGL_OUTPUT");
        if (String.IsNullOrEmpty(output))
            throw new Exception("UNITY2HTML_WEBGL_OUTPUT was not set.");

        string[] scenes = EditorBuildSettings.scenes
            .Where(scene => scene.enabled && File.Exists(scene.path))
            .Select(scene => scene.path).ToArray();

        if (scenes.Length == 0)
        {
            scenes = AssetDatabase.FindAssets("t:Scene")
                .Select(AssetDatabase.GUIDToAssetPath)
                .Where(path => path.EndsWith(".unity", StringComparison.OrdinalIgnoreCase))
                .OrderBy(path => path).ToArray();
            if (scenes.Length == 0)
                throw new Exception("No Unity scenes were exported. Cannot build a playable WebGL player.");
            EditorBuildSettings.scenes = scenes
                .Select(path => new EditorBuildSettingsScene(path, true)).ToArray();
        }

        Directory.CreateDirectory(output);
        var options = new BuildPlayerOptions {
            scenes = scenes,
            locationPathName = Path.Combine(output, "index.html"),
            target = BuildTarget.WebGL,
            options = BuildOptions.None
        };
        BuildReport report = BuildPipeline.BuildPlayer(options);
        if (report.summary.result != BuildResult.Succeeded)
            throw new Exception("WebGL build result: " + report.summary.result +
                " (errors: " + report.summary.totalErrors + ")");
        Debug.Log("UNITY2HTML_WEBGL_SUCCESS:" + report.summary.totalSize);
    }
}
'''


def build_webgl(project_root: Path, output: Path, editor: str = "Unity") -> dict:
    """Build an exported Unity project using Unity Editor and its WebGL module."""
    import os
    project = find_unity_project(project_root)
    if project is None:
        return {"success": False, "available": False,
                "error": "No reconstructed Unity project found (expected Assets/ and ProjectSettings/). "
                         "AssetRipper must successfully export a project first."}
    tool = available(editor)
    if not tool:
        return {"success": False, "available": False, "project": str(project),
                "error": f"Unity Editor executable not found: {editor}. Install Unity Editor with WebGL Build Support."}
    output = output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    editor_dir = project / "Assets" / "Editor"
    editor_dir.mkdir(parents=True, exist_ok=True)
    (editor_dir / "Unity2HTMLWebGLBuilder.cs").write_text(WEBGL_BUILDER, encoding="utf-8")
    log_file = output.parent / "unity-webgl-build.log"
    command = [tool, "-batchmode", "-nographics", "-quit",
               "-projectPath", str(project), "-executeMethod", "Unity2HTMLWebGLBuilder.Build",
               "-logFile", str(log_file)]
    env = os.environ.copy()
    env["UNITY2HTML_WEBGL_OUTPUT"] = str(output)
    try:
        proc = subprocess.run(command, cwd=project, env=env, text=True,
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                              check=False, timeout=4 * 60 * 60)
        log = proc.stdout[-20000:]
        if log_file.is_file():
            log += "\n" + log_file.read_text(encoding="utf-8", errors="replace")[-30000:]
        success = proc.returncode == 0 and (output / "index.html").is_file()
        return {"success": success, "available": True, "returncode": proc.returncode,
                "project": str(project), "output_dir": str(output),
                "preview_ready": success, "command": command, "log": log[-40000:],
                "error": None if success else
                    "Unity did not produce webgl-build/index.html. Check the log for missing modules, "
                    "license problems, unsupported assets, or project compile errors."}
    except subprocess.TimeoutExpired:
        return {"success": False, "available": True, "project": str(project),
                "output_dir": str(output), "error": "Unity WebGL build timed out after four hours."}
    except OSError as exc:
        return {"success": False, "available": True, "project": str(project), "error": str(exc)}
