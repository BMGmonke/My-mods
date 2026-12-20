from __future__ import annotations

import hashlib
import json
import os
import platform
import re
import shutil
import tarfile
import urllib.error
import urllib.request
import zipfile
from pathlib import Path

CACHE = Path(os.environ.get("UNITY2HTML_TOOL_CACHE", Path.home() / ".cache" / "unity2html" / "tools"))
CATALOG = {
    "assetripper": {
        "repo": "AssetRipper/AssetRipper",
        "patterns": {
            "linux-x64": ("linux_x64", "linux-x64"),
            "linux-arm64": ("linux_arm64", "linux-arm64"),
            "windows-x64": ("win_x64", "win-x64"),
            "windows-arm64": ("win_arm64", "win-arm64"),
            "macos-x64": ("mac_x64", "osx-x64"),
            "macos-arm64": ("mac_arm64", "osx-arm64"),
        },
    },
    "cpp2il": {
        "repo": "SamboyCoding/Cpp2IL",
        "patterns": {
            "linux-x64": ("linux-x64", "linux_x64"),
            "linux-arm64": ("linux-arm64", "linux_arm64"),
            "windows-x64": ("win-x64", "win_x64"),
            "windows-arm64": ("win-arm64", "win_arm64"),
            "macos-x64": ("osx-x64", "mac-x64"),
            "macos-arm64": ("osx-arm64", "mac-arm64"),
        },
    },
}

def platform_key() -> str:
    system = platform.system().lower()
    if getattr(__import__("sys"), "getandroidapilevel", None) or os.environ.get("PREFIX", "").startswith("/data/data/com.termux"):
        system = "android"
    machine = platform.machine().lower()
    arch = "arm64" if machine in {"aarch64", "arm64"} else "x64" if machine in {"x86_64", "amd64"} else machine
    if system == "darwin":
        system = "macos"
    elif system == "windows":
        system = "windows"
    elif system == "linux":
        system = "linux"
    return f"{system}-{arch}"

def _request(url: str):
    request = urllib.request.Request(url, headers={
        "User-Agent": "Unity2HTML-Toolchain/0.4",
        "Accept": "application/vnd.github+json",
    })
    return urllib.request.urlopen(request, timeout=30)

def _release(tool: str) -> dict:
    repo = CATALOG[tool]["repo"]
    with _request(f"https://api.github.com/repos/{repo}/releases/latest") as response:
        return json.load(response)

def _pick_asset(tool: str, release: dict, key: str) -> dict | None:
    variants = CATALOG[tool]["patterns"].get(key, ())
    for asset in release.get("assets", []):
        name = asset.get("name", "").lower()
        if any(v in name for v in variants) and (
            name.endswith((".zip", ".tar.xz", ".tar.gz", ".tgz"))
            or tool == "cpp2il" and "cpp2il" in name
        ):
            return asset
    return None

def find_executable(name: str) -> str | None:
    key = name.lower().replace(".exe", "")
    folder = CACHE / ("assetripper" if "asset" in key else "cpp2il" if "cpp2il" in key else key)
    if not folder.exists():
        return None
    candidates = [p for p in folder.rglob("*") if p.is_file()
                  and p.name.lower().startswith(key)
                  and (os.name != "nt" or p.suffix.lower() == ".exe")]
    if not candidates and os.name != "nt":
        candidates = [p for p in folder.rglob("*") if p.is_file() and os.access(p, os.X_OK)]
    return str(candidates[0]) if candidates else None

def status() -> dict:
    key = platform_key()
    tools = {}
    for tool in CATALOG:
        path = CACHE / tool
        executable = find_executable(tool)
        tools[tool] = {
            "installed": executable is not None,
            "path": str(executable) if executable else None,
            "supported_platform": key in CATALOG[tool]["patterns"],
            "platform": key,
        }
    return {"platform": key, "cache": str(CACHE), "tools": tools}

def _safe_extract(archive: Path, destination: Path) -> None:
    destination.mkdir(parents=True, exist_ok=True)
    base = destination.resolve()
    if zipfile.is_zipfile(archive):
        with zipfile.ZipFile(archive) as zf:
            for item in zf.infolist():
                target = (destination / item.filename).resolve()
                if base not in target.parents and target != base:
                    raise ValueError("Archive contains an unsafe path")
            zf.extractall(destination)
        return
    with tarfile.open(archive, "r:*") as tf:
        members = []
        for item in tf.getmembers():
            target = (destination / item.name).resolve()
            if base not in target.parents and target != base:
                raise ValueError("Archive contains an unsafe path")
            if item.issym() or item.islnk() or item.isdev():
                continue
            members.append(item)
        tf.extractall(destination, members=members)

def install(tool: str) -> dict:
    if tool not in CATALOG:
        return {"success": False, "error": "Unknown tool"}
    key = platform_key()
    if key not in CATALOG[tool]["patterns"]:
        return {"success": False, "error": f"No published {tool} binary is configured for {key}"}
    try:
        release = _release(tool)
        asset = _pick_asset(tool, release, key)
        if not asset:
            return {"success": False, "error": f"No compatible {key} asset in the latest {tool} release"}
        CACHE.mkdir(parents=True, exist_ok=True)
        staging = CACHE / f".{tool}-download"
        shutil.rmtree(staging, ignore_errors=True)
        staging.mkdir(parents=True)
        archive = staging / asset["name"]
        with _request(asset["browser_download_url"]) as response, archive.open("wb") as output:
            shutil.copyfileobj(response, output)
        digest = asset.get("digest")
        if digest and digest.startswith("sha256:"):
            actual = hashlib.sha256(archive.read_bytes()).hexdigest()
            if actual.lower() != digest.split(":", 1)[1].lower():
                raise ValueError("Downloaded archive SHA-256 does not match GitHub's release digest")
        destination = CACHE / tool
        temporary = CACHE / f".{tool}-unpack"
        shutil.rmtree(temporary, ignore_errors=True)
        if zipfile.is_zipfile(archive) or tarfile.is_tarfile(archive):
            _safe_extract(archive, temporary)
        else:
            temporary.mkdir(parents=True, exist_ok=True)
            shutil.copy2(archive, temporary / archive.name)
        archive_hash = hashlib.sha256(archive.read_bytes()).hexdigest()
        shutil.rmtree(destination, ignore_errors=True)
        temporary.rename(destination)
        shutil.rmtree(staging, ignore_errors=True)
        for item in destination.rglob("*"):
            if item.is_file() and not item.suffix:
                try:
                    item.chmod(item.stat().st_mode | 0o111)
                except OSError:
                    pass
        return {"success": True, "tool": tool, "version": release.get("tag_name"),
                "path": str(destination), "asset": asset["name"],
                "sha256": archive_hash,
                "digest_verified": bool(digest)}
    except (OSError, ValueError, urllib.error.URLError, json.JSONDecodeError) as exc:
        return {"success": False, "tool": tool, "error": str(exc)}
