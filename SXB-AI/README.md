# SXB-AI

Local-first web research assistant for Termux / Android ARM64.

## What it does
- Searches a configured SearXNG JSON endpoint.
- Fetches permitted public HTML/text pages with size and rate limits.
- Respects robots.txt, rejects private/loopback destinations, and never follows redirects automatically.
- Stores source-attributed knowledge in SQLite.
- Retrieves relevant passages for chat with a local llama.cpp server.
- Exports review-required candidate training records.

Important: the SQLite knowledge base is retrieval-based learning, not neural-network weight training. This Android version does not pretend to continuously modify model weights. Literal coverage of the entire internet is impossible; search engines expose only a subset of public content.

## Install
In Termux:
    pkg update -y && pkg upgrade -y
    pkg install -y git
    git clone https://github.com/BMGmonke/My-mods.git
    cd My-mods/SXB-AI
    bash install.sh

Edit config.json and set search_url to a SearXNG instance that you are authorized to use and that supports JSON output.

## Local model
The default configuration uses the OpenAI-compatible local Ollama endpoint at 127.0.0.1:11434/v1 and model qwen-local:latest. If that model is already installed, start Ollama in Termux and keep config.json at those defaults.

Alternatively, install llama.cpp using its current Android instructions: https://github.com/ggml-org/llama.cpp. Put a compatible GGUF model at models/model.gguf, start llama-server on 127.0.0.1:8080, then change llm_base_url and llm_model in config.json to match.

Do not expose either local inference server to the public internet.

## Commands
    python sxb.py status
    python sxb.py research "Android machine learning"
    python sxb.py ingest https://example.org/article
    python sxb.py ask "What have you learned about Android?"
    python sxb.py chat
    python sxb.py export
    python sxb.py worker

## Background
Install Termux:Boot from its official distribution. Copy boot/sxb-ai to ~/.termux/boot/sxb-ai and make it executable:
    mkdir -p ~/.termux/boot && cp boot/sxb-ai ~/.termux/boot/sxb-ai && chmod +x ~/.termux/boot/sxb-ai

The worker runs bounded cycles and sleeps between them. Android Doze and battery management can still suspend it. Use Wi-Fi and charging. Background execution is best-effort, not guaranteed.

## Safety and limits
- No login/paywall/CAPTCHA/access-control bypass.
- No execution of downloaded scripts or webpage instructions.
- Public HTTP(S) pages only; robots.txt and per-host delay enforced.
- Configurable per-cycle, daily, and download-size limits.
- Web content is untrusted reference material.
- Training exports require human review and are not a trained model.
