from __future__ import annotations

import hashlib
import shutil
import zipfile
from pathlib import Path, PurePosixPath


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def extract_apk(apk: Path, destination: Path, max_uncompressed_gb: float = 16) -> list[str]:
    if not apk.is_file() or apk.suffix.lower() != ".apk":
        raise ValueError(f"Not an APK file: {apk}")
    if max_uncompressed_gb <= 0:
        raise ValueError("Maximum uncompressed size must be greater than zero")
    if not zipfile.is_zipfile(apk):
        raise ValueError("Input is not a valid APK/ZIP archive")

    destination.mkdir(parents=True, exist_ok=True)
    extracted: list[str] = []
    total = 0
    root = destination.resolve()

    with zipfile.ZipFile(apk) as archive:
        bad = archive.testzip()
        if bad:
            raise ValueError(f"APK CRC check failed: {bad}")

        for info in archive.infolist():
            if info.is_dir():
                continue
            total += info.file_size
            if total > max_uncompressed_gb * 1024**3:
                raise ValueError("Uncompressed APK exceeds configured safety limit")

            # ZIP member names use forward slashes; normalize backslashes too.
            name = info.filename.replace("\\", "/")
            posix = PurePosixPath(name)
            if posix.is_absolute() or ".." in posix.parts:
                continue

            target = (root / Path(*posix.parts)).resolve()
            if target != root and root not in target.parents:
                continue
            target.parent.mkdir(parents=True, exist_ok=True)
            with archive.open(info) as src, target.open("wb") as dst:
                shutil.copyfileobj(src, dst)
            extracted.append(posix.as_posix())

    return extracted

def extract_apk_set(apks: list[Path], destination: Path, max_uncompressed_gb: float = 16) -> list[str]:
    """Extract a base APK and its split APKs into one shared Unity data tree."""
    if not apks:
        raise ValueError("No APK files were supplied")
    extracted: list[str] = []
    for apk in apks:
        print(f"  Reading {apk.name}…")
        extracted.extend(extract_apk(apk, destination, max_uncompressed_gb))
    return extracted


def installed_apk_paths(package: str, rish: str | None = None) -> list[str]:
    """Ask Android Package Manager for installed APK/split paths through Shizuku rish."""
    import os
    import shlex
    import subprocess

    candidates = [rish, os.path.expanduser("~/rish"), "rish"]
    executable = next((str(Path(item).expanduser()) for item in candidates
                       if item and (Path(item).expanduser().is_file() or shutil.which(item))), None)
    if not executable:
        raise ValueError("Shizuku rish was not found. Set --rish /path/to/rish or install ~/rish.")
    command = [executable, "-c", f"pm path {shlex.quote(package)}"]
    result = subprocess.run(command, text=True, stdout=subprocess.PIPE,
                            stderr=subprocess.PIPE, check=False)
    if result.returncode:
        raise ValueError("Shizuku could not query Package Manager: " + result.stderr.strip())
    paths = [line.strip()[8:] for line in result.stdout.splitlines()
             if line.strip().startswith("package:")]
    if not paths:
        raise ValueError(f"No installed APK paths found for package {package!r}")
    return paths


def extract_installed_package(package: str, destination: Path,
                              max_uncompressed_gb: float = 16,
                              rish: str | None = None) -> list[str]:
    """Stream each installed APK through Shizuku, extract it, then discard its temporary copy."""
    import os
    import shlex
    import subprocess
    import tempfile

    paths = installed_apk_paths(package, rish)
    rish_exec = rish or (str(Path.home() / "rish") if (Path.home() / "rish").is_file()
                         else shutil.which("rish"))
    if not rish_exec:
        raise ValueError("Shizuku rish executable is unavailable.")
    destination.mkdir(parents=True, exist_ok=True)
    extracted: list[str] = []
    for index, source in enumerate(paths):
        name = Path(source).name or f"split-{index}.apk"
        print(f"  Streaming {name} from installed app…")
        fd, temp_name = tempfile.mkstemp(prefix=".unity2html-", suffix=".apk",
                                         dir=str(destination.parent))
        try:
            with os.fdopen(fd, "wb") as stream:
                proc = subprocess.run([str(Path(rish_exec).expanduser()),
                                       "-c", f"cat {shlex.quote(source)}"],
                                      stdout=stream, stderr=subprocess.PIPE, check=False)
                if proc.returncode:
                    raise ValueError(f"Shizuku could not read {source}: "
                                     + proc.stderr.decode("utf-8", "replace").strip())
            extracted.extend(extract_apk(Path(temp_name), destination, max_uncompressed_gb))
        finally:
            try:
                os.unlink(temp_name)
            except FileNotFoundError:
                pass
    return extracted

