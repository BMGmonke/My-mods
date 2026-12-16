#!/usr/bin/env python3
"""Loopback-only web control panel for SXB-AI."""
import contextlib
import io
import json
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlparse

import scratch

HOST = "127.0.0.1"
PORT = 8765
ROOT = Path(__file__).resolve().parent
INDEX = ROOT / "index.html"
state_lock = threading.RLock()
train_lock = threading.Lock()
state = {"busy": False, "task": "idle", "last_error": "", "last_result": "", "worker": False, "round": 0}
stop_worker = threading.Event()
log_lines = []

def log(message):
    line = time.strftime("%H:%M:%S") + "  " + str(message)
    with state_lock:
        log_lines.append(line)
        del log_lines[:-100]
    print(line, flush=True)

def run_task(name, fn):
    def target():
        with state_lock:
            state.update(busy=True, task=name, last_error="")
        buf = io.StringIO()
        try:
            with contextlib.redirect_stdout(buf):
                result = fn()
            output = buf.getvalue().strip()
            if output:
                for line in output.splitlines():
                    log(line)
            with state_lock:
                state["last_result"] = str(result or output or "Done")
            log(name + " completed")
        except Exception as exc:
            with state_lock:
                state["last_error"] = str(exc)
            log(name + " failed: " + str(exc))
        finally:
            with state_lock:
                state.update(busy=False, task="idle")
    threading.Thread(target=target, daemon=True).start()

def worker_loop():
    topics = ["science", "computer science", "astronomy", "history", "biology", "mathematics", "engineering"]
    while not stop_worker.is_set():
        with state_lock:
            state["round"] += 1
            n = state["round"]
        
        if train_lock.acquire(blocking=False):
            try:
                with state_lock:
                    state.update(busy=True, task="research + training", last_error="")
                log("Research round " + str(n) + ": collecting 50 random articles")
                scratch.collect_random(50)
                scratch.train(300, 16)
            except Exception as exc:
                with state_lock:
                    state["last_error"] = str(exc)
                log("Worker error: " + str(exc))
            finally:
                with state_lock:
                    state.update(busy=False, task="idle")
                train_lock.release()
        else:
            log("Worker waiting: another training task is running")
        stop_worker.wait(20)
    with state_lock:
        state["worker"] = False
        state["busy"] = False
        state["task"] = "idle"
    log("Background worker stopped")

class Handler(BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass

    def send_json(self, code, data):
        raw = json.dumps(data).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(raw)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(raw)

    def body(self):
        size = int(self.headers.get("Content-Length", "0"))
        if size > 20000:
            raise ValueError("Request too large")
        return json.loads(self.rfile.read(size) or b"{}")

    def do_GET(self):
        path = urlparse(self.path).path
        if path == "/":
            data = INDEX.read_bytes()
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)
        elif path == "/api/status":
            with state_lock:
                snap = dict(state)
                snap["corpus_bytes"] = scratch.CORPUS.stat().st_size if scratch.CORPUS.exists() else 0
                snap["corpus_ready"] = scratch.CORPUS.exists() and scratch.CORPUS.stat().st_size >= 100
                snap["checkpoint"] = scratch.MODEL.exists()
                snap["logs"] = list(log_lines[-30:])
            self.send_json(200, snap)
        else:
            self.send_json(404, {"error": "Not found"})

    def do_POST(self):
        path = urlparse(self.path).path
        try:
            data = self.body()
            if path == "/api/chat":
                prompt = str(data.get("message", "")).strip()
                if not prompt or len(prompt) > 1000:
                    return self.send_json(400, {"error": "Enter a message under 1000 characters."})
                if not scratch.CORPUS.exists() or scratch.CORPUS.stat().st_size < 100:
                    return self.send_json(400, {"error": "Training corpus is missing or empty. Collect random articles first; expected file: " + str(scratch.CORPUS)})
                if not scratch.MODEL.exists():
                    return self.send_json(400, {"error": "No model checkpoint found. Start training after collecting articles."})
                if not train_lock.acquire(blocking=False):
                    return self.send_json(409, {"error": "Training is writing the model. Try chatting again in a moment."})
                try:
                    answer = scratch.generate_text(prompt, length=240)
                finally:
                    train_lock.release()
                return self.send_json(200, {"reply": answer[len(prompt):].strip() or answer})
            if path == "/api/learn":
                count = max(1, min(1000, int(data.get("count", 1000))))
                if state["busy"]:
                    return self.send_json(409, {"error": "A task is already running."})
                run_task("random article research", lambda: scratch.collect_random(count))
                return self.send_json(202, {"ok": True})
            if path == "/api/train":
                steps = max(100, min(500000, int(data.get("steps", 500000))))
                if state["busy"]:
                    return self.send_json(409, {"error": "A task is already running."})
                def do_train():
                    with train_lock:
                        scratch.train(steps, 32)
                run_task("training", do_train)
                return self.send_json(202, {"ok": True})
            if path == "/api/worker/start":
                if state["worker"]:
                    return self.send_json(409, {"error": "Worker is already running."})
                stop_worker.clear()
                with state_lock:
                    state["worker"] = True
                threading.Thread(target=worker_loop, daemon=True).start()
                log("Background research-and-training worker started")
                return self.send_json(202, {"ok": True})
            if path == "/api/worker/stop":
                stop_worker.set()
                return self.send_json(200, {"ok": True})
            return self.send_json(404, {"error": "Not found"})
        except Exception as exc:
            return self.send_json(400, {"error": str(exc)})

if __name__ == "__main__":
    print("SXB-AI web panel: http://127.0.0.1:" + str(PORT), flush=True)
    print("Localhost only. Keep this server running while using the page.", flush=True)
    ThreadingHTTPServer((HOST, PORT), Handler).serve_forever()
