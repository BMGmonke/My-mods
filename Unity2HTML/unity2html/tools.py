from __future__ import annotations
import shutil, subprocess
from pathlib import Path

def available(name: str) -> str | None:
    return shutil.which(name)

def run_tool(command: list[str], cwd: Path | None = None) -> dict:
    if not command or not available(command[0]):
        return {"available": False, "command": command, "error": "Executable not found"}
    proc = subprocess.run(command, cwd=cwd, text=True, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT, check=False)
    return {"available": True, "returncode": proc.returncode, "output": proc.stdout[-12000:]}

def recover_scripts(root: Path, out: Path, backend: str) -> dict:
    out.mkdir(parents=True, exist_ok=True)
    if backend == "Mono":
        assemblies = list(root.rglob("*.dll"))
        copied = []
        for dll in assemblies:
            if "managed" in str(dll).lower() or dll.name.lower() == "assembly-csharp.dll":
                target = out / "mono" / dll.name
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(dll.read_bytes())
                copied.append(str(target))
        decompiler = available("ilspycmd")
        return {"mode": "Mono", "assemblies_copied": copied,
                "ilspycmd_available": bool(decompiler),
                "decompile_hint": "ilspycmd -p -o <output-dir> <Assembly-CSharp.dll>" if decompiler else
                "Install ILSpy command-line tool (ilspycmd) to decompile managed assemblies."}
    if backend == "IL2CPP":
        metadata = list(root.rglob("global-metadata.dat"))
        libs = [p for p in root.rglob("*") if p.name.lower() in {"libil2cpp.so","gameassembly.dll"}]
        return {"mode": "IL2CPP", "metadata": [str(p) for p in metadata],
                "native_libraries": [str(p) for p in libs],
                "cpp2il_available": bool(available("Cpp2IL") or available("cpp2il")),
                "recovery_hint": "Use a compatible Cpp2IL release with the matching metadata and native binary. Output is reconstructed metadata/assemblies, not original source."}
    return {"mode": "unknown", "note": "No recognizable Mono or IL2CPP runtime was found."}
