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
