# SXB-AI

SXB-AI has two separate experimental paths:

- `scratch.py`: a tiny byte-level neural language model initialized with random weights. It collects public Wikipedia article text, trains its own weights with next-byte prediction, saves a checkpoint, and generates text locally.
- `sxb.py`: the older retrieval/chat prototype. Its SQLite database does not change neural model weights and its chat command still requires a separate local inference server.

## Localhost web control panel

Start the Termux server:

```sh
cd ~/My-mods/SXB-AI
git pull
python server.py
```

Open this address in the phone's browser: `http://127.0.0.1:8765`.

The page talks to the Python process over loopback. It supports local chat, collecting up to 1,000 randomly selected Wikipedia articles per collection, manual training (default 500,000 steps), and a background research-and-training worker. Research currently selects random articles from Wikipedia's public API; it does not crawl the entire web. Requests are spaced at least 2.5 seconds apart, use batches of 10, and automatically honor Retry-After / exponential backoff after HTTP 429 or server errors. Collecting 1,000 articles will therefore take several minutes or longer. A 500,000-step run can take a very long time on a phone. Keep the Termux process running while using the page; stop the server with Ctrl+C. The server binds only to `127.0.0.1`, so it is not exposed to your Wi-Fi network.

## Run the from-scratch model (Pixel 10a / Termux ARM64)

Clone the repository and install Termux packages:

```sh
git clone https://github.com/BMGmonke/My-mods.git
cd My-mods/SXB-AI
bash install.sh
```

Collect training text from the public Wikipedia API:

```sh
python scratch.py learn "computer science"
python scratch.py learn "astronomy"
python scratch.py learn "biology"
```

Train from random initialization:

```sh
python scratch.py train --steps 500000
```

Chat / generate:

```sh
python scratch.py chat
```

The checkpoint is saved at `models/sxb-from-scratch.npz`. Later training resumes from that checkpoint. To start completely over, delete that checkpoint and run training again.

## Automatic research-and-train loop

```sh
python scratch.py worker
```

It repeatedly collects a small batch of public Wikipedia articles and performs a short training run. Stop with Ctrl+C. Keep the phone charging and monitor temperature and storage; Android may suspend background work.

## What this model actually is

This is a deliberately tiny byte-level neural next-byte predictor with random initialization. It is real neural weight training, not retrieval and not fine-tuning. It is a proof-of-concept, not a capable conversational assistant: early output will be noisy and it has no reliable instruction-following ability. It learns statistical patterns from the collected text, not verified facts in a human-like way.

It does not use Qwen, another pretrained model, or a pretrained tokenizer. It uses byte IDs 0–255 as its vocabulary. The first version is a small feed-forward neural language model, not a large Transformer. The Pixel can experiment with this scale; it cannot realistically pretrain a modern general-purpose LLM from scratch.

## Internet source and limits

The first collector uses the Wikimedia public API, so it does not need SearXNG. It only collects search results and article extracts from Wikipedia, not the entire internet. The collector spaces API requests at least 2.5 seconds apart, uses batches of 10, and honors Retry-After / exponential backoff after HTTP 429 or server errors. Respect Wikimedia's terms and do not treat scraped text as automatically accurate or licensed for every downstream use.

## Existing retrieval prototype

The older `sxb.py` program remains separate. Its SQLite index and local chat are retrieval-augmented assistance, not scratch training. See `config.example.json` for its configuration.
