#!/usr/bin/env python3
"""SXB-AI: tiny byte-level neural language model, initialized from random weights."""
import argparse, json, random, time, threading
from pathlib import Path
from urllib.parse import urlencode
from urllib.request import Request, urlopen
from urllib.error import HTTPError, URLError
from email.utils import parsedate_to_datetime
from datetime import datetime, timezone
import numpy as np

ROOT = Path(__file__).resolve().parent
DATA = ROOT / "data"
MODELS = ROOT / "models"
CORPUS = DATA / "web-corpus.txt"
MODEL = MODELS / "sxb-from-scratch.npz"
API = "https://en.wikipedia.org/w/api.php"
UA = "SXB-AI/0.1 (local educational research tool)"
VOCAB = 256
EMBED = 24
HIDDEN = 96
_last_api_request = 0.0
_api_lock = threading.Lock()

def api_get(params):
    """Polite Wikimedia API client with throttling and retry/backoff."""
    global _last_api_request
    url = API + "?" + urlencode(params)
    for attempt in range(8):
        with _api_lock:
            wait = 4.0 - (time.monotonic() - _last_api_request)
            if wait > 0:
                time.sleep(wait)
            _last_api_request = time.monotonic()
        req = Request(url, headers={"User-Agent": UA, "Accept": "application/json"})
        try:
            with urlopen(req, timeout=45) as response:
                return json.loads(response.read().decode("utf-8"))
        except HTTPError as exc:
            if exc.code == 429 or 500 <= exc.code <= 599:
                retry_after = exc.headers.get("Retry-After", "")
                delay = min(300, 20 * (2 ** attempt))
                if retry_after:
                    try:
                        delay = max(delay, float(retry_after))
                    except ValueError:
                        try:
                            when = parsedate_to_datetime(retry_after)
                            delay = max(delay, (when - datetime.now(timezone.utc)).total_seconds())
                        except (TypeError, ValueError, OverflowError):
                            pass
                delay = max(1, min(600, delay))
                print(f"Wikipedia HTTP {exc.code}; waiting {delay:.0f}s before retry.", flush=True)
                time.sleep(delay)
                continue
            raise
        except (URLError, TimeoutError, json.JSONDecodeError) as exc:
            if attempt == 7:
                raise
            delay = min(180, 8 * (2 ** attempt))
            print(f"Wikipedia connection issue ({exc}); retrying in {delay}s.", flush=True)
            time.sleep(delay)
    raise RuntimeError("Wikipedia API unavailable after repeated retries.")

def collect_random(count=1000):
    """Collect up to count distinct random public Wikipedia articles."""
    DATA.mkdir(parents=True, exist_ok=True)
    count = max(1, min(1000, int(count)))
    seen_file = DATA / "collected-pageids.json"
    try:
        seen = set(json.loads(seen_file.read_text(encoding="utf-8")))
    except (OSError, ValueError):
        seen = set()
    found = []
    while len(found) < count:
        take = min(10, count - len(found))
        result = api_get({"action":"query", "generator":"random", "grnnamespace":0,
                          "grnlimit":take, "prop":"info", "format":"json"})
        pages = result.get("query", {}).get("pages", {})
        fresh = [str(p["pageid"]) for p in pages.values()
                 if str(p["pageid"]) not in seen and str(p["pageid"]) not in found]
        found.extend(fresh)
        if not pages:
            break
        # Do not spin forever if random results keep hitting previously collected IDs.
        if len(found) < count and not fresh:
            time.sleep(2)
    added = 0
    DATA.mkdir(parents=True, exist_ok=True)
    for offset in range(0, len(found), 5):
        batch = found[offset:offset+5]
        result = api_get({"action":"query", "pageids":"|".join(batch),
                          "prop":"extracts", "explaintext":1,
                          "exsectionformat":"plain", "format":"json"})
        pages = result.get("query", {}).get("pages", {})
        with CORPUS.open("a", encoding="utf-8") as out:
            for page in pages.values():
                article = page.get("extract", "").strip()
                pid = str(page.get("pageid", ""))
                if len(article) > 300:
                    out.write("\n\n" + page.get("title", "Untitled") + "\n" + article[:50000])
                    added += 1
                if pid:
                    seen.add(pid)
        time.sleep(1)
    seen_file.write_text(json.dumps(sorted(seen)), encoding="utf-8")
    print(f"Collected {added} new random articles (requested up to {count}). Corpus: {CORPUS}", flush=True)
    return added

def init_model():
    rng = np.random.default_rng()
    return {
        "E": (rng.standard_normal((VOCAB, EMBED)) * 0.04).astype(np.float32),
        "W1": (rng.standard_normal((EMBED*32, HIDDEN)) * np.sqrt(2/(EMBED*32))).astype(np.float32),
        "b1": np.zeros(HIDDEN, dtype=np.float32),
        "W2": (rng.standard_normal((HIDDEN, VOCAB)) * 0.02).astype(np.float32),
        "b2": np.zeros(VOCAB, dtype=np.float32),
    }

def load_model():
    if not MODEL.exists():
        raise RuntimeError("No trained checkpoint found. Collect articles, then train the model.")
    with np.load(MODEL) as z:
        return {k: z[k].astype(np.float32) for k in ("E","W1","b1","W2","b2")}

def save_model(m):
    MODELS.mkdir(parents=True, exist_ok=True)
    np.savez_compressed(MODEL, **m)

def train(steps=500000, batch=32):
    if not CORPUS.exists() or CORPUS.stat().st_size < 100:
        raise RuntimeError("No training corpus yet. Use Collect random articles first.")
    raw = CORPUS.read_bytes()
    if len(raw) < 64:
        raise RuntimeError("Training corpus is too small; collect more articles.")
    # Existing model checkpoints retain their learned weights.
    m = load_model() if MODEL.exists() else init_model()
    rng = np.random.default_rng()
    ctx = 32
    lr = 0.001
    beta1, beta2, eps = 0.9, 0.999, 1e-8
    params = list(m)
    m1 = {k: np.zeros_like(m[k]) for k in params}
    m2 = {k: np.zeros_like(m[k]) for k in params}
    report_every = max(1, min(1000, steps // 20))
    for step in range(1, steps + 1):
        starts = rng.integers(ctx, len(raw)-1, size=batch)
        x = np.stack([np.frombuffer(raw[i-ctx:i], dtype=np.uint8) for i in starts])
        y = np.frombuffer(bytes(raw[i] for i in starts), dtype=np.uint8).astype(np.int64)
        emb = m["E"][x].reshape(batch, ctx*EMBED)
        z1 = emb @ m["W1"] + m["b1"]
        h = np.maximum(z1, 0)
        logits = h @ m["W2"] + m["b2"]
        logits -= logits.max(axis=1, keepdims=True)
        probs = np.exp(logits)
        probs /= probs.sum(axis=1, keepdims=True)
        probs[np.arange(batch), y] -= 1
        probs /= batch
        grads = {}
        grads["W2"] = h.T @ probs
        grads["b2"] = probs.sum(axis=0)
        dh = probs @ m["W2"].T
        dh[z1 <= 0] = 0
        grads["W1"] = emb.T @ dh
        grads["b1"] = dh.sum(axis=0)
        demb = dh @ m["W1"].T
        grads["E"] = np.zeros_like(m["E"])
        np.add.at(grads["E"], x.reshape(-1), demb.reshape(-1, EMBED))
        for k in params:
            m1[k] = beta1*m1[k] + (1-beta1)*grads[k]
            m2[k] = beta2*m2[k] + (1-beta2)*(grads[k]*grads[k])
            mh = m1[k] / (1-beta1**step)
            vh = m2[k] / (1-beta2**step)
            m[k] -= lr * mh / (np.sqrt(vh) + eps)
        if step % report_every == 0 or step == steps:
            save_model(m)
            print(f"Training step {step}/{steps}; corpus {len(raw):,} bytes; checkpoint saved.", flush=True)
    save_model(m)
    return f"Finished {steps:,} steps; checkpoint saved to {MODEL}"

def generate_text(prompt, length=240, temperature=0.9):
    m = load_model()
    ctx = 32
    data = bytearray(prompt.encode("utf-8", errors="replace"))
    if not data:
        data.extend(b" ")
    for _ in range(max(1, int(length))):
        tail = bytes(data[-ctx:]).rjust(ctx, b" ")
        x = np.frombuffer(tail, dtype=np.uint8).astype(np.int64)
        emb = m["E"][x].reshape(1, ctx*EMBED)
        h = np.maximum(emb @ m["W1"] + m["b1"], 0)
        logits = (h @ m["W2"] + m["b2"])[0]
        logits = logits - logits.max()
        p = np.exp(logits / max(0.15, float(temperature)))
        p /= p.sum()
        nxt = int(np.random.choice(VOCAB, p=p))
        data.append(nxt)
    return data.decode("utf-8", errors="replace")

def main():
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("learn")
    p.add_argument("--count", type=int, default=1000)
    p = sub.add_parser("train")
    p.add_argument("--steps", type=int, default=500000)
    p.add_argument("--batch", type=int, default=32)
    p = sub.add_parser("chat")
    p = sub.add_parser("worker")
    p.add_argument("--rounds", type=int, default=0)
    a = parser.parse_args()
    if a.cmd == "learn":
        collect_random(a.count)
    elif a.cmd == "train":
        print(train(a.steps, a.batch))
    elif a.cmd == "chat":
        while True:
            try:
                prompt = input("You: ").strip()
            except (EOFError, KeyboardInterrupt):
                break
            if prompt.lower() in ("quit", "exit"):
                break
            print("SXB-AI:", generate_text(prompt))
    elif a.cmd == "worker":
        n = 0
        while not a.rounds or n < a.rounds:
            try:
                collect_random(50)
                train(300, 16)
            except Exception as exc:
                print("Worker cycle failed:", exc, flush=True)
            n += 1
            time.sleep(30)

if __name__ == "__main__":
    main()
