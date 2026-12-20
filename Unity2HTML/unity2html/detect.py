from __future__ import annotations
import re
from pathlib import Path

VERSION_RE = re.compile(rb"\\b20\\d{2}\\.\\d+\\.\\d+[abfp]\\d+\\b")
def detect(root: Path) -> dict:
    files = [p for p in root.rglob("*") if p.is_file()]
    names = [p.relative_to(root).as_posix() for p in files]
    metadata = [n for n in names if Path(n).name.lower() == "global-metadata.dat"]
    il2cpp_libs = [n for n in names if Path(n).name.lower() in {"libil2cpp.so", "gameassembly.dll"}]
    mono_dlls = [n for n in names if n.lower().endswith(".dll") and ("managed" in n.lower() or "assembly-csharp" in n.lower())]
    mono_native = [n for n in names if "mono" in n.lower() and Path(n).suffix.lower() in {".so", ".dll"}]
    backend = "IL2CPP" if metadata or il2cpp_libs else ("Mono" if mono_dlls or mono_native else "unknown")
    version = None
    for candidate in files:
        if candidate.name.lower() in {"globalgamemanagers", "boot.config"}:
            try:
                match = VERSION_RE.search(candidate.read_bytes()[:12*1024*1024])
                if match:
                    version = match.group().decode()
                    break
            except OSError:
                pass
    return {"unity_version": version, "backend": backend, "metadata": metadata,
            "il2cpp_libraries": il2cpp_libs, "managed_assemblies": mono_dlls,
            "mono_libraries": mono_native, "file_count": len(files)}
