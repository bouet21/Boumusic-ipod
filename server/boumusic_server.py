#!/usr/bin/env python3
"""
Boumusic iPod Funnel Server (v1.0.0)
Servidor HTTP ultra-ligero sin dependencias externas (Python 3 stdlib) diseñado para
servir tu biblioteca de música al iPod touch 2G (iOS 4.2.1) por LAN o Tailscale Funnel.

Uso rápido:
    python boumusic_server.py --dir "D:\\Musica" --port 8765 --token "mi-clave-secreta"
    tailscale funnel 8765
"""

import argparse
import http.server
import json
import mimetypes
import os
import posixpath
import socketserver
import sys
import urllib.parse
from pathlib import Path

AUDIO_EXTENSIONS = {".mp3", ".m4a", ".aac", ".wav", ".aiff", ".aif", ".caf"}


def parse_artist_title(filename: str):
    stem = Path(filename).stem
    if " - " in stem:
        parts = stem.split(" - ", 1)
        return parts[0].strip() or "Desconocido", parts[1].strip() or stem
    return "Desconocido", stem


def safe_resolve_path(root_dir: Path, rel_path: str):
    """Resuelve una ruta relativa garantizando que nunca salga de root_dir (anti path-traversal)."""
    raw = (rel_path or "").replace("\\", "/")
    parts = [p for p in raw.split("/") if p]
    if any(p == ".." for p in parts):
        return None
    normalized = posixpath.normpath("/" + "/".join(parts)).lstrip("/")
    if normalized == ".":
        normalized = ""
    candidate = (root_dir / normalized).resolve()
    root_resolved = root_dir.resolve()
    try:
        candidate.relative_to(root_resolved)
    except ValueError:
        return None
    return candidate


def list_directory_items(root_dir: Path, rel_path: str):
    target = safe_resolve_path(root_dir, rel_path)
    if target is None or not target.exists() or not target.is_dir():
        return None

    dirs = []
    files = []
    root_resolved = root_dir.resolve()

    try:
        entries = sorted(target.iterdir(), key=lambda p: p.name.lower())
    except OSError:
        entries = []

    for entry in entries:
        if entry.name.startswith("."):
            continue
        rel = entry.resolve().relative_to(root_resolved).as_posix()
        if entry.is_dir():
            dirs.append({"name": entry.name, "path": rel})
        elif entry.is_file() and entry.suffix.lower() in AUDIO_EXTENSIONS:
            artist, title = parse_artist_title(entry.name)
            try:
                size = entry.stat().st_size
            except OSError:
                size = 0
            files.append({
                "name": entry.name,
                "path": rel,
                "title": title,
                "artist": artist,
                "size": size,
            })

    current_rel = target.relative_to(root_resolved).as_posix()
    if current_rel == ".":
        current_rel = ""
    return {
        "path": current_rel,
        "dirs": dirs,
        "files": files,
    }


def search_audio_files(root_dir: Path, query: str, limit: int = 80):
    q = (query or "").strip().lower()
    if not q:
        return []
    root_resolved = root_dir.resolve()
    results = []
    for dirpath, dirnames, filenames in os.walk(root_resolved):
        dirnames[:] = sorted(d for d in dirnames if not d.startswith("."))
        for fname in sorted(filenames):
            if fname.startswith("."):
                continue
            if Path(fname).suffix.lower() not in AUDIO_EXTENSIONS:
                continue
            if q in fname.lower() or q in os.path.basename(dirpath).lower():
                full = Path(dirpath) / fname
                rel = full.relative_to(root_resolved).as_posix()
                artist, title = parse_artist_title(fname)
                try:
                    size = full.stat().st_size
                except OSError:
                    size = 0
                results.append({
                    "name": fname,
                    "path": rel,
                    "title": title,
                    "artist": artist,
                    "size": size,
                })
                if len(results) >= limit:
                    return results
    return results


def count_audio_files(root_dir: Path, max_count: int = 50000):
    total = 0
    for _, dirnames, filenames in os.walk(root_dir):
        dirnames[:] = [d for d in dirnames if not d.startswith(".")]
        for fname in filenames:
            if not fname.startswith(".") and Path(fname).suffix.lower() in AUDIO_EXTENSIONS:
                total += 1
                if total >= max_count:
                    return total
    return total


def create_handler(root_dir: Path, auth_token: str):
    class BoumusicHandler(http.server.BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def log_message(self, format, *args):
            sys.stdout.write("[Boumusic-Server] %s - %s\n" % (self.address_string(), format % args))
            sys.stdout.flush()

        def _send_json(self, code: int, payload: dict):
            # ASCII-safe JSON (\uXXXX) para máxima compatibilidad con parsers ligeros en iOS 4.2.1
            data = json.dumps(payload, ensure_ascii=True, separators=(",", ":")).encode("utf-8")
            self.send_response(code)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Connection", "close")
            self.end_headers()
            self.wfile.write(data)

        def _check_auth(self, query_params: dict) -> bool:
            if not auth_token:
                return True
            hdr = (self.headers.get("X-Boumusic-Token") or "").strip()
            if hdr == auth_token:
                return True
            qtok = (query_params.get("token", [""])[0] or "").strip()
            return qtok == auth_token

        def do_GET(self):
            parsed = urllib.parse.urlsplit(self.path)
            route = parsed.path.rstrip("/") or "/"
            params = urllib.parse.parse_qs(parsed.query)

            if route == "/":
                self._send_json(200, {
                    "ok": True,
                    "app": "Boumusic-iPod-Server",
                    "version": "1.0.0",
                    "authRequired": bool(auth_token),
                })
                return

            if not self._check_auth(params):
                self._send_json(401, {"ok": False, "error": "Token invalido o requerido"})
                return

            if route == "/api/ping":
                self._send_json(200, {
                    "ok": True,
                    "app": "Boumusic-iPod-Server",
                    "version": "1.0.0",
                    "tracks": count_audio_files(root_dir),
                })
                return

            if route == "/api/list":
                rel_path = params.get("path", [""])[0]
                listing = list_directory_items(root_dir, rel_path)
                if listing is None:
                    self._send_json(404, {"ok": False, "error": "Carpeta no encontrada"})
                    return
                listing["ok"] = True
                self._send_json(200, listing)
                return

            if route == "/api/search":
                q = params.get("q", [""])[0]
                results = search_audio_files(root_dir, q)
                self._send_json(200, {"ok": True, "query": q, "files": results})
                return

            if route == "/api/download":
                rel_path = params.get("path", [""])[0]
                target = safe_resolve_path(root_dir, rel_path)
                if target is None or not target.exists() or not target.is_file():
                    self._send_json(404, {"ok": False, "error": "Archivo no encontrado"})
                    return
                if target.suffix.lower() not in AUDIO_EXTENSIONS:
                    self._send_json(403, {"ok": False, "error": "Formato no permitido"})
                    return

                file_size = target.stat().st_size
                mime, _ = mimetypes.guess_type(target.name)
                if not mime:
                    mime = "audio/mpeg"

                self.send_response(200)
                self.send_header("Content-Type", mime)
                self.send_header("Content-Length", str(file_size))
                self.send_header("Accept-Ranges", "bytes")
                self.send_header("Connection", "close")
                self.end_headers()

                try:
                    with open(target, "rb") as f:
                        while True:
                            chunk = f.read(32768)
                            if not chunk:
                                break
                            self.wfile.write(chunk)
                except (BrokenPipeError, ConnectionResetError):
                    pass
                return

            self._send_json(404, {"ok": False, "error": "Ruta no encontrada"})

    return BoumusicHandler


class ThreadingHTTPServer(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True
    allow_reuse_address = True


def main():
    parser = argparse.ArgumentParser(description="Boumusic iPod Funnel Server (HTTP ligero para iPod touch 2G)")
    parser.add_argument("--dir", "-d", default=str(Path.home() / "Music"), help="Carpeta raíz de música")
    parser.add_argument("--host", default="0.0.0.0", help="IP de escucha (default: 0.0.0.0)")
    parser.add_argument("--port", "-p", type=int, default=8765, help="Puerto HTTP (default: 8765)")
    parser.add_argument("--token", "-t", default="", help="Clave/Token de acceso (MUY recomendado con Tailscale Funnel)")
    args = parser.parse_args()

    root = Path(args.dir).expanduser().resolve()
    if not root.exists() or not root.is_dir():
        print(f"ERROR: La carpeta de musica no existe: {root}")
        sys.exit(1)

    handler_cls = create_handler(root, args.token.strip())
    httpd = ThreadingHTTPServer((args.host, args.port), handler_cls)
    print("============================================================")
    print("  Boumusic iPod Funnel Server v1.0.0")
    print(f"  Carpeta : {root}")
    print(f"  Local   : http://127.0.0.1:{args.port}")
    print(f"  Token   : {'ACTIVADO (protegido)' if args.token.strip() else 'SIN TOKEN (solo recomendado en LAN)'}")
    print("------------------------------------------------------------")
    print("  Para exponerlo por Tailscale Funnel (HTTPS publico):")
    print(f"    tailscale funnel {args.port}")
    print("============================================================")
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        print("\nServidor detenido.")
        httpd.server_close()


if __name__ == "__main__":
    main()
