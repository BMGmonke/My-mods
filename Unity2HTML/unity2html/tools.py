from __future__ import annotations

import shutil
import subprocess
from pathlib import Path


def available(name: str) -> str | None:
    candidate = Path(name).expanduser()
    if candidate.is_file():
        return str(candidate.resolve())
    return shutil.which(name)


def run_tool(command: list[str], cwd: Path | None = None, timeout: int = 1800) -> dict:
    if not command or not available(command[0]):
        return {
            "available": False,
            "command": command,
            "error": f"Executable not found: {command[0] if command else '(empty command)'}",
        }
    try:
        proc = subprocess.run(
            command,
            cwd=cwd,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            check=False,
            timeout=timeout,
        )
        return {
            "available": True,
            "returncode": proc.returncode,
            "output": proc.stdout[-20000:],
        }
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
        assemblies = sorted(
            path for path in root.rglob("*.dll")
            if "managed" in str(path).lower() or path.name.lower() == "assembly-csharp.dll"
        )
        copied = []
        for index, dll in enumerate(assemblies):
            target = out / "mono" / f"{index:04d}_{dll.name}"
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(dll, target)
            copied.append(str(target))
        return {
            "mode": "Mono",
            "assemblies_copied": copied,
            "ilspycmd_available": bool(available("ilspycmd")),
            "decompile_hint": "Run with --decompile-mono to generate C# projects when ilspycmd is installed.",
        }

    if backend == "IL2CPP":
        metadata = sorted(root.rglob("global-metadata.dat"))
        libraries = [
            path for path in root.rglob("*")
            if path.is_file() and path.name.lower() in {"libil2cpp.so", "gameassembly.dll"}
        ]
        return {
            "mode": "IL2CPP",
            "metadata": [str(path) for path in metadata],
            "native_libraries": [str(path) for path in libraries],
            "cpp2il_available": bool(available("Cpp2IL") or available("cpp2il")),
            "recovery_hint": (
                "IL2CPP requires a compatible metadata/native-binary pair and a version-matched "
                "reconstruction tool. Recovered output is not the original C# source."
            ),
        }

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
        result["assembly"] = str(source)
        result["output_dir"] = str(target)
        results.append(result)

    return {
        "available": True,
        "assemblies_attempted": len(results),
        "assemblies_succeeded": sum(item.get("returncode") == 0 for item in results),
        "results": results,
    }


def export_unity_project(input_dir: Path, output_dir: Path, executable: str = "AssetRipper") -> dict:
    """Invoke the AssetRipper CLI distribution that supports --cli/-i/-o."""
    tool = available(executable)
    if not tool:
        return {"available": False, "error": f"Could not find {executable}"}

    output_dir.mkdir(parents=True, exist_ok=True)
    command = [
        tool, "--cli", "--input", str(input_dir),
        "--output", str(output_dir), "--mode", "Unity",
    ]
    result = run_tool(command, timeout=7200)
    result["command"] = command
    result["output_dir"] = str(output_dir)
    return result
