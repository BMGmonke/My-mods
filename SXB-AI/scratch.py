#!/usr/bin/env python3
"""SXB-AI: tiny byte-level neural language model, random initialization only."""
import argparse, json, random, time
from pathlib import Path
from urllib.parse import urlencode
from urllib.request import Request, urlopen
from urllib.error import HTTPError, URLError
from email.utils import parsedate_to_datetime
from datetime import datetime, timezone
import threading
import numpy as np

_last_api_request = 0.0
_api_lock = threading.Lock()

def api_get(params):
    """Polite Wikimedia API client: throttle every request and back off on 429/5xx."""
    global _last_api_request
    url = API + "?" + urlencode(params)
    for attempt in range(8):
        with _api_lock:
            wait = 2.5 - (time.monotonic() - _last_api_request)
            if wait > 0:
                time.sleep(wait)
            _last_api_request = time.monotonic()
        req = Request(url, headers={"User-Agent": UA, "Accept": "application/json"})
        try:
            with urlopen(req, timeout=40) as response:
                return json.loads(response.read().decode("utf-8"))
        except HTTPError as exc:
            if exc.code == 429 or 500 <= exc.code <= 599:
                retry_after = exc.headers.get("Retry-After", "")
                delay = min(180, 15 * (2 ** attempt))
                if retry_after:
                    try:
                        delay = max(delay, float(retry_after))
                    except ValueError:
                        try:
                            when = parsedate_to_datetime(retry_after)
                            delay = max(delay, (when - datetime.now(timezone.utc)).total_seconds())
                        except (TypeError, ValueError, OverflowError):
                            pass
                delay = max(1, min(300, delay))
                print(f"Wikipedia returned HTTP {exc.code}; pausing {delay:.0f}s before retry ({attempt+1}/8).", flush=True)
                time.sleep(delay)
                continue
            raise
        except (URLError, TimeoutError, json.JSONDecodeError) as exc:
            if attempt == 7:
                raise
            delay = min(120, 5 * (2 ** attempt))
            print(f"Wikipedia connection issue ({exc}); retrying in {delay}s ({attempt+1}/8).", flush=True)
            time.sleep(delay)
    raise RuntimeError("Wikipedia API remained unavailable after 8 attempts.")

