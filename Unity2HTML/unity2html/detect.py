from __future__ import annotations

import re
from pathlib import Path

VERSION_RE = re.compile(rb"\b20\d{2}\.\d+\.\d+[abfp]\d+\b")


def detect(root: Path) -> dict:
    files = [path for path in root.rglob("*") if path.is_file()]
    names = [path.relative_to(root).as_posix() for path in files]
    metadata = [name for name in names if Path(name).name.lower() == "global-metadata.dat"]
    il2cpp_libs = [
        name for name in names
        if Path(name).name.lower() in {"libil2cpp.so", "gameassembly.dll"}
    ]
    mono_dlls = [
        name for name in names
        if name.lower().endswith(".dll")
        and ("managed" in name.lower() or "assembly-csharp" in name.lower())
    ]
    mono_native = [
        name for name in names
        if "mono" in name.lower() and Path(name).suffix.lower() in {".so", ".dll"}
    ]
    backend = "IL2CPP" if metadata or il2cpp_libs else (
        "Mono" if mono_dlls or mono_native else "unknown"
    )

    version = None
    for candidate in files:
        if candidate.name.lower() in {"globalgamemanagers", "boot.config"}:
            try:
                match = VERSION_RE.search(candidate.read_bytes()[:12 * 1024 * 1024])
                if match:
                    version = match.group().decode("ascii")
                    break
            except OSError:
                continue

    return {
        "unity_version": version,
        "backend": backend,
        "metadata": metadata,
        "il2cpp_libraries": il2cpp_libs,
        "managed_assemblies": mono_dlls,
        "mono_libraries": mono_native,
        "file_count": len(files),
    }
