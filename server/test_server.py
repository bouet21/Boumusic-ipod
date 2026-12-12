import json
import tempfile
import threading
import unittest
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

from boumusic_server import (
    ThreadingHTTPServer,
    create_handler,
    list_directory_items,
    safe_resolve_path,
    search_audio_files,
)


class BoumusicServerTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        (self.root / "Rock").mkdir()
        (self.root / "Rock" / "Queen - Bohemian Rhapsody.mp3").write_bytes(b"ID3FAKEAUDIO1234567890")
        (self.root / "Daft Punk - One More Time.m4a").write_bytes(b"M4AFAKEDATA")
        (self.root / "secret.txt").write_text("no audio")

        handler = create_handler(self.root, "clave123")
        self.server = ThreadingHTTPServer(("127.0.0.1", 0), handler)
        self.port = self.server.server_address[1]
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()

    def tearDown(self):
        self.server.shutdown()
        self.server.server_close()
        self.tmp.cleanup()

    def test_path_traversal_blocked(self):
        self.assertIsNone(safe_resolve_path(self.root, "../../etc/passwd"))
        self.assertIsNone(safe_resolve_path(self.root, "../outside.mp3"))
        self.assertIsNotNone(safe_resolve_path(self.root, "Rock"))

    def test_auth_required(self):
        with self.assertRaises(urllib.error.HTTPError) as ctx:
            urllib.request.urlopen(f"http://127.0.0.1:{self.port}/api/ping")
        self.assertEqual(401, ctx.exception.code)

    def test_ping_list_search_download(self):
        req = urllib.request.Request(
            f"http://127.0.0.1:{self.port}/api/ping",
            headers={"X-Boumusic-Token": "clave123"},
        )
        with urllib.request.urlopen(req) as resp:
            data = json.loads(resp.read().decode("utf-8"))
            self.assertTrue(data["ok"])
            self.assertEqual(2, data["tracks"])

        req_list = urllib.request.Request(
            f"http://127.0.0.1:{self.port}/api/list",
            headers={"X-Boumusic-Token": "clave123"},
        )
        with urllib.request.urlopen(req_list) as resp:
            data = json.loads(resp.read().decode("utf-8"))
            self.assertEqual(1, len(data["dirs"]))
            self.assertEqual(1, len(data["files"]))
            self.assertEqual("Daft Punk", data["files"][0]["artist"])
            self.assertEqual("One More Time", data["files"][0]["title"])

        found = search_audio_files(self.root, "bohemian")
        self.assertEqual(1, len(found))
        self.assertEqual("Rock/Queen - Bohemian Rhapsody.mp3", found[0]["path"])

        dl_path = urllib.parse.quote("Rock/Queen - Bohemian Rhapsody.mp3")
        req_dl = urllib.request.Request(
            f"http://127.0.0.1:{self.port}/api/download?path={dl_path}",
            headers={"X-Boumusic-Token": "clave123"},
        )
        with urllib.request.urlopen(req_dl) as resp:
            self.assertEqual(b"ID3FAKEAUDIO1234567890", resp.read())


if __name__ == "__main__":
    unittest.main()
