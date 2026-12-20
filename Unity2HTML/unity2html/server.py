from __future__ import annotations

import json
import mimetypes
import os
import re
import subprocess
import sys
import threading
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, quote, unquote, urlparse

from . import toolchain

ROOT = Path.cwd()
WORK = Path(os.environ.get("UNITY2HTML_WORKDIR", ROOT / "unity2html-work")).resolve()
INBOX = WORK / "inbox"
OUTPUTS = WORK / "jobs"
MAX_UPLOAD = int(os.environ.get("UNITY2HTML_MAX_UPLOAD", str(2 * 1024**3)))
JOBS: dict[str, dict] = {}
LOCK = threading.Lock()


def run_job(job_id: str, apk: Path, output: Path, options: list[str]) -> None:
    command = [sys.executable, "-m", "unity2html", str(apk), "-o", str(output), *options]
    with LOCK:
        JOBS[job_id]["status"] = "running"
        JOBS[job_id]["command"] = command
    try:
        process = subprocess.Popen(command, cwd=ROOT, stdout=subprocess.PIPE,
                                   stderr=subprocess.STDOUT, text=True, bufsize=1)
        lines = []
        assert process.stdout is not None
        for line in process.stdout:
            lines.append(line.rstrip())
            with LOCK:
                JOBS[job_id]["log"] = "\n".join(lines[-250:])
        code = process.wait()
        with LOCK:
            JOBS[job_id]["status"] = "complete" if code == 0 else "failed"
            JOBS[job_id]["returncode"] = code
            JOBS[job_id]["result_url"] = f"/jobs/{job_id}/web/"
            if (output / "webgl-build" / "index.html").is_file():
                JOBS[job_id]["webgl_url"] = f"/jobs/{job_id}/webgl-build/"
    except Exception as exc:
        with LOCK:
            JOBS[job_id]["status"] = "failed"
            JOBS[job_id]["log"] = str(exc)


class Handler(BaseHTTPRequestHandler):
    server_version = "Unity2HTMLPanel/1.0"

    def _json(self, payload: dict, status: int = 200) -> None:
        body = json.dumps(payload).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self) -> None:
        parsed = urlparse(self.path)
        if parsed.path == "/api/toolchain":
            return self._json(toolchain.status())
        if parsed.path == "/api/jobs":
            with LOCK:
                jobs = list(JOBS.values())
            return self._json({"jobs": jobs})
        match = re.fullmatch(r"/api/jobs/([a-f0-9]{12})", parsed.path)
        if match:
            with LOCK:
                job = JOBS.get(match.group(1))
            return self._json(job or {"error": "Job not found"}, 200 if job else 404)
        if parsed.path.startswith("/jobs/"):
            return self._serve_job_file(parsed.path)
        if parsed.path in {"/", "/index.html"}:
            return self._serve_file(ROOT / "panel" / "index.html")
        self._json({"error": "Not found"}, 404)

    def do_POST(self) -> None:
        parsed = urlparse(self.path)
        if parsed.path == "/api/toolchain/install":
            try:
                length = int(self.headers.get("Content-Length", "0"))
                if length <= 0 or length > 4096:
                    return self._json({"error": "Invalid request body"}, 400)
                payload = json.loads(self.rfile.read(length))
                result = toolchain.install(str(payload.get("tool", "")))
                return self._json(result, 200 if result.get("success") else 400)
            except (ValueError, json.JSONDecodeError) as exc:
                return self._json({"error": str(exc)}, 400)
        if parsed.path != "/api/import":
            return self._json({"error": "Not found"}, 404)
        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            return self._json({"error": "Invalid Content-Length"}, 400)
        if length <= 0 or length > MAX_UPLOAD:
            return self._json({"error": f"Upload must be between 1 byte and {MAX_UPLOAD} bytes"}, 413)
        filename = unquote(self.headers.get("X-Filename", "game.apk"))
        filename = Path(filename.replace("\\", "/")).name
        if not filename.lower().endswith(".apk"):
            return self._json({"error": "Please upload an .apk file"}, 400)
        INBOX.mkdir(parents=True, exist_ok=True)
        job_id = uuid.uuid4().hex[:12]
        apk = INBOX / f"{job_id}_{filename}"
        remaining = length
        try:
            with apk.open("wb") as target:
                while remaining:
                    chunk = self.rfile.read(min(1024 * 1024, remaining))
                    if not chunk:
                        raise ConnectionError("Upload ended before all bytes arrived")
                    target.write(chunk)
                    remaining -= len(chunk)
        except Exception as exc:
            apk.unlink(missing_ok=True)
            return self._json({"error": f"Upload failed: {exc}"}, 400)

        query = parse_qs(parsed.query)
        options = []
        if query.get("decompile_mono") == ["1"]:
            options.append("--decompile-mono")
        if query.get("recover_il2cpp") == ["1"]:
            options.append("--recover-il2cpp")
        if query.get("export_unity_project") == ["1"] or query.get("build_webgl") == ["1"]:
            options.append("--export-unity-project")
        if query.get("build_webgl") == ["1"]:
            options.append("--build-webgl")
        if query.get("unity_editor", [""])[0].strip():
            options.extend(["--unity-editor", query["unity_editor"][0]])
        output = OUTPUTS / job_id
        job = {"id": job_id, "filename": filename, "status": "queued",
               "log": "APK uploaded. Waiting for analysis…", "result_url": None}
        with LOCK:
            JOBS[job_id] = job
        thread = threading.Thread(target=run_job, args=(job_id, apk, output, options), daemon=True)
        thread.start()
        self._json(job, 202)

    def _serve_file(self, path: Path) -> None:
        if not path.is_file():
            self._json({"error": "File not found"}, 404)
            return
        data = path.read_bytes()
        filename = path.name
        encoding = None
        if filename.endswith(".br"):
            filename, encoding = filename[:-3], "br"
        elif filename.endswith(".gz"):
            filename, encoding = filename[:-3], "gzip"
        content_type = mimetypes.guess_type(filename)[0] or "application/octet-stream"
        if filename.endswith(".wasm"):
            content_type = "application/wasm"
        elif filename.endswith(".data"):
            content_type = "application/octet-stream"
        elif filename.endswith(".js"):
            content_type = "application/javascript"
        self.send_response(200)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(data)))
        if encoding:
            self.send_header("Content-Encoding", encoding)
        self.send_header("X-Content-Type-Options", "nosniff")
        self.end_headers()
        self.wfile.write(data)

    def _serve_job_file(self, path: str) -> None:
        match = re.fullmatch(r"/jobs/([a-f0-9]{12})/(.+)", path)
        if not match:
            self._json({"error": "Invalid result path"}, 404)
            return
        job_id, relative = match.groups()
        if relative.endswith("/"):
            relative += "index.html"
        target = (OUTPUTS / job_id / relative).resolve()
        base = (OUTPUTS / job_id).resolve()
        if base not in target.parents and target != base:
            return self._json({"error": "Invalid path"}, 400)
        self._serve_file(target)

    def log_message(self, fmt: str, *args) -> None:
        print("[Unity2HTML] " + fmt % args)


def main() -> int:
    INBOX.mkdir(parents=True, exist_ok=True)
    OUTPUTS.mkdir(parents=True, exist_ok=True)
    host = "127.0.0.1"
    port = int(os.environ.get("UNITY2HTML_PORT", "8765"))
    server = ThreadingHTTPServer((host, port), Handler)
    print(f"Unity2HTML panel: http://{host}:{port}")
    print(f"Upload limit: {MAX_UPLOAD / 1024**3:.1f} GiB")
    print("Localhost only; keep this panel private.")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nStopping Unity2HTML panel…")
    finally:
        server.server_close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
