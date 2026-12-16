#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
case "$(uname -m)" in
  aarch64|arm64) ;;
  *) echo "SXB-AI currently targets 64-bit ARM Android (aarch64)."; exit 1 ;;
esac
pkg update -y
pkg install -y python git clang cmake make pkg-config
python -m pip install --upgrade pip
python -m pip install -r requirements.txt
mkdir -p data models logs
if [ ! -f config.json ]; then cp config.example.json config.json; fi
echo
echo "SXB-AI Python environment is ready."
echo "Next: edit config.json and set search_url to your permitted SearXNG JSON endpoint."
echo "Then install/build llama.cpp and put a compatible GGUF at models/model.gguf."
echo "See README.md for the llama-server command and Termux:Boot setup."
