#!/usr/bin/env bash
set -e
DIR="${1:-$HOME/Music}"
TOKEN="${2:-}"
PORT="${PORT:-8765}"
echo "Iniciando Boumusic iPod Funnel Server en :$PORT ($DIR)"
echo "Para exponer por Tailscale Funnel ejecuta: tailscale funnel $PORT"
exec python3 "$(dirname "$0")/boumusic_server.py" --dir "$DIR" --port "$PORT" --token "$TOKEN"
