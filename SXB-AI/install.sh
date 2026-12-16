#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
case "$(uname -m)" in
  aarch64|arm64) ;;
  *) echo "SXB-AI currently targets 64-bit ARM Android (aarch64)."; exit 1 ;;
esac
pkg update -y
pkg install -y python git clang cmake make pkg-config python-numpy python-requests
mkdir -p data models logs
if [ ! -f config.json ]; then cp config.example.json config.json; fi
echo
echo "SXB-AI dependencies installed."
echo "Scratch model: python scratch.py learn \"science\""
echo "Then train:    python scratch.py train"
echo "Then chat:     python scratch.py chat"
