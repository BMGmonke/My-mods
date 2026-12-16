#!/usr/bin/env python3
"""SXB-AI: tiny byte-level neural language model, random initialization only."""
import argparse, json, random, time
from pathlib import Path
from urllib.parse import urlencode
from urllib.request import Request, urlopen
import numpy as np

def api_get(params):
    url = API + "?" + urlencode(params)
    req = Request(url, headers={"User-Agent": UA, "Accept": "application/json"})
    with urlopen(req, timeout=25) as response:
        return json.loads(response.read().decode("utf-8"))

ROOT = Path(__file__).resolve().parent
DATA = ROOT / "data"
MODEL = ROOT / "models" / "sxb-from-scratch.npz"
CORPUS = DATA / "web-corpus.txt"
API = "https://en.wikipedia.org/w/api.php"
UA = "SXB-AI/0.2 (personal educational research project)"

def collect(topic, pages=25):
    """Collect many matching public encyclopedia articles, following API continuation."""
    DATA.mkdir(exist_ok=True)
    pages = max(1, min(200, int(pages)))
    seen_file = DATA / "collected-pageids.json"
    try:
        seen = set(json.loads(seen_file.read_text(encoding="utf-8")))
    except (OSError, ValueError):
        seen = set()
    found = []
    continuation = {}
    while len(found) < pages:
        params = {"action":"query","list":"search","srsearch":topic,
                  "srlimit":min(50, pages-len(found)),"format":"json"}
        params.update(continuation)
        result = api_get(params)
        for item in result.get("query",{}).get("search",[]):
            pid = str(item["pageid"])
            if pid not in seen:
                found.append((pid, item.get("title","")))
        continuation = result.get("continue", {})
        if not continuation or not result.get("query",{}).get("search"):
            break
    added = 0
    for offset in range(0, len(found), 50):
        batch = found[offset:offset+50]
        result = api_get({"action":"query","pageids":"|".join(pid for pid,_ in batch),
            "prop":"extracts","explaintext":1,"exsectionformat":"plain","format":"json"})
        pages_data = result.get("query",{}).get("pages",{})
        with CORPUS.open("a", encoding="utf-8") as f:
            for page in pages_data.values():
                article = page.get("extract","").strip()
                if len(article) > 300:
                    f.write("\\n\\n" + page.get("title","") + "\\n" + article[:50000])
                    added += 1
                    seen.add(str(page.get("pageid")))
    seen_file.write_text(json.dumps(sorted(seen)), encoding="utf-8")
    print(f"Collected {added} new articles for {topic!r} (requested up to {pages}). Corpus: {CORPUS}")
    return added

def init_model():
    # Every parameter is randomly initialized. No pretrained weights/tokenizer.
    rng = np.random.default_rng()
    return {
      "E": (rng.standard_normal((256,24))*0.06).astype(np.float32),
      "W1": (rng.standard_normal((32*24,96))*0.025).astype(np.float32),
      "b1": np.zeros(96,np.float32),
      "W2": (rng.standard_normal((96,256))*0.025).astype(np.float32),
      "b2": np.zeros(256,np.float32)
    }

def train(steps=500000, batch=32):
    if not CORPUS.exists() or CORPUS.stat().st_size < 1000:
        raise SystemExit("No training corpus yet. Run: python scratch.py learn \"science\"")
    raw = CORPUS.read_bytes()
    data = np.frombuffer(raw,dtype=np.uint8).astype(np.int64)
    if len(data) < 100:
        raise SystemExit("Not enough text collected yet.")
    m = init_model()
    if MODEL.exists():
        old = np.load(MODEL)
        m = {k:old[k].astype(np.float32) for k in ("E","W1","b1","W2","b2")}
        print("Resuming SXB-AI checkpoint.")
    # Adam state
    keys=list(m); mom={k:np.zeros_like(m[k]) for k in keys}; vel={k:np.zeros_like(m[k]) for k in keys}
    lr=0.001; ctx=32
    for step in range(1,steps+1):
        ix=np.random.randint(ctx,len(data)-1,size=batch)
        x=np.stack([data[i-ctx:i] for i in ix])
        y=data[ix]
        emb=m["E"][x].reshape(batch,-1)
        h0=emb@m["W1"]+m["b1"]; h=np.tanh(h0)
        logits=h@m["W2"]+m["b2"]; logits-=logits.max(axis=1,keepdims=True)
        probs=np.exp(logits); probs/=probs.sum(axis=1,keepdims=True)
        loss=-np.log(probs[np.arange(batch),y]+1e-9).mean()
        d=probs; d[np.arange(batch),y]-=1; d/=batch
        grads={}
        grads["W2"]=h.T@d; grads["b2"]=d.sum(axis=0)
        dh=(d@m["W2"].T)*(1-h*h)
        grads["W1"]=emb.T@dh; grads["b1"]=dh.sum(axis=0)
        demb=dh@m["W1"].T
        grads["E"]=np.zeros_like(m["E"])
        np.add.at(grads["E"],x.reshape(-1),demb.reshape(-1,24))
        for k in keys:
            mom[k]=0.9*mom[k]+0.1*grads[k]
            vel[k]=0.999*vel[k]+0.001*(grads[k]**2)
            m[k]-=lr*(mom[k]/(1-0.9**step))/(np.sqrt(vel[k]/(1-0.999**step))+1e-8)
        if step%100==0: print(f"step {step}/{steps} loss={loss:.4f}",flush=True)
    MODEL.parent.mkdir(exist_ok=True)
    np.savez(MODEL,**m)
    print("Saved trained-from-random checkpoint:",MODEL)

def generate_text(prompt, length=300, temperature=0.9):
    if not MODEL.exists(): raise SystemExit("Train first: python scratch.py train")
    z=np.load(MODEL); m={k:z[k] for k in ("E","W1","b1","W2","b2")}
    out=bytearray(prompt.encode("utf-8",errors="replace"))
    ctx=32
    for _ in range(length):
        x=np.zeros(ctx,dtype=np.int64)
        tail=out[-ctx:]; x[-len(tail):]=np.frombuffer(tail,dtype=np.uint8)
        h=np.tanh(m["E"][x].reshape(1,-1)@m["W1"]+m["b1"])
        logits=(h@m["W2"]+m["b2"])[0]/max(0.15,temperature)
        logits-=logits.max(); p=np.exp(logits); p/=p.sum()
        nxt=np.random.choice(256,p=p)
        out.append(nxt)
    return out.decode("utf-8",errors="replace")

def generate(prompt, length=300, temperature=0.9):
    print(generate_text(prompt, length, temperature))

def main():
    p=argparse.ArgumentParser()
    sub=p.add_subparsers(dest="cmd",required=True)
    q=sub.add_parser("learn"); q.add_argument("topic",nargs="+"); q.add_argument("--pages",type=int,default=25)
    q=sub.add_parser("train"); q.add_argument("--steps",type=int,default=500000); q.add_argument("--batch",type=int,default=32)
    q=sub.add_parser("chat")
    q=sub.add_parser("worker"); q.add_argument("--rounds",type=int,default=0)
    a=p.parse_args()
    if a.cmd=="learn": collect(" ".join(a.topic),a.pages)
    elif a.cmd=="train": train(a.steps,a.batch)
    elif a.cmd=="chat":
        print("SXB-AI scratch chat. Tiny experimental model; /exit to quit.")
        while True:
            try: prompt=input("\nYou> ").strip()
            except (EOFError,KeyboardInterrupt): break
            if prompt.lower() in ("/exit","/quit"): break
            if prompt: generate(prompt)
    elif a.cmd=="worker":
        topics=["science","computer science","astronomy","history","biology","mathematics","engineering"]
        n=0
        while not a.rounds or n<a.rounds:
            topic=topics[n%len(topics)]
            try:
                collect(topic,3)
                train(300,16)
            except Exception as e: print("Worker cycle failed:",e)
            n+=1; time.sleep(30)

if __name__=="__main__": main()
