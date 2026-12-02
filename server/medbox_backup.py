#!/usr/bin/env python3
"""MedBox backup server (runs on your own home server).

Keeps one JSON file per medicine and its photos. Only answers devices on the
Tailscale network (100.64.0.0/10) or localhost. Standard library only.
Deleting moves files to trash/ instead of removing them.

  GET    /health                      -> {"ok": true}
  GET    /api/medicines               -> {"<uuid>": {...}, ...}
  PUT    /api/medicines/<uuid>        body: JSON object
  DELETE /api/medicines/<uuid>        -> moves record + photos to trash/
  PUT    /api/photos/<uuid>-<1|2>.jpg body: JPEG
  GET    /api/photos/<uuid>-<1|2>.jpg
"""
import ipaddress
import json
import os
import re
import tempfile
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

DATA = Path(os.environ.get("MEDBOX_DATA", "/var/lib/medbox-backup"))
PORT = int(os.environ.get("MEDBOX_PORT", "8081"))
TAILNET = ipaddress.ip_network("100.64.0.0/10")
MAX_JSON = 64 * 1024
MAX_PHOTO = 8 * 1024 * 1024
UUID = r"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}"
MED_RE = re.compile(rf"^/api/medicines/({UUID})$")
PHOTO_RE = re.compile(rf"^/api/photos/(({UUID})-[12]\.jpg)$")


def write_atomic(path: Path, data: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=path.parent, suffix=".tmp")
    with os.fdopen(fd, "wb") as f:
        f.write(data)
    os.replace(tmp, path)


class Handler(BaseHTTPRequestHandler):
    server_version = "MedBoxBackup/1"

    def allowed(self) -> bool:
        try:
            ip = ipaddress.ip_address(self.client_address[0])
        except ValueError:
            return False
        return ip in TAILNET or ip.is_loopback

    def reply(self, code: int, obj=None, body: bytes = None, ctype="application/json") -> None:
        if body is None:
            body = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def read_body(self, limit: int):
        length = int(self.headers.get("Content-Length") or 0)
        if length <= 0 or length > limit:
            return None
        return self.rfile.read(length)

    def do_GET(self):
        if not self.allowed():
            return self.reply(403, {"error": "tailnet only"})
        if self.path == "/health":
            return self.reply(200, {"ok": True})
        if self.path == "/api/medicines":
            out = {}
            for p in sorted((DATA / "medicines").glob("*.json")):
                try:
                    out[p.stem] = json.loads(p.read_text())
                except (OSError, ValueError):
                    pass
            return self.reply(200, out)
        m = PHOTO_RE.match(self.path)
        if m:
            p = DATA / "photos" / m.group(1)
            if p.is_file():
                return self.reply(200, body=p.read_bytes(), ctype="image/jpeg")
            return self.reply(404, {"error": "no photo"})
        self.reply(404, {"error": "not found"})

    def do_PUT(self):
        if not self.allowed():
            return self.reply(403, {"error": "tailnet only"})
        m = MED_RE.match(self.path)
        if m:
            raw = self.read_body(MAX_JSON)
            try:
                obj = json.loads(raw) if raw else None
            except ValueError:
                obj = None
            if not isinstance(obj, dict):
                return self.reply(400, {"error": "JSON object expected"})
            write_atomic(DATA / "medicines" / f"{m.group(1)}.json",
                         json.dumps(obj, ensure_ascii=False, indent=1).encode())
            return self.reply(200, {"saved": m.group(1)})
        m = PHOTO_RE.match(self.path)
        if m:
            raw = self.read_body(MAX_PHOTO)
            if not raw or not raw.startswith(b"\xff\xd8"):
                return self.reply(400, {"error": "JPEG expected"})
            write_atomic(DATA / "photos" / m.group(1), raw)
            return self.reply(200, {"saved": m.group(1)})
        self.reply(404, {"error": "not found"})

    def do_DELETE(self):
        if not self.allowed():
            return self.reply(403, {"error": "tailnet only"})
        m = MED_RE.match(self.path)
        if not m:
            return self.reply(404, {"error": "not found"})
        uid = m.group(1)
        trash = DATA / "trash" / time.strftime("%Y-%m-%d")
        moved = 0
        for p in [DATA / "medicines" / f"{uid}.json", *(DATA / "photos").glob(f"{uid}-*.jpg")]:
            if p.is_file():
                trash.mkdir(parents=True, exist_ok=True)
                os.replace(p, trash / p.name)
                moved += 1
        self.reply(200 if moved else 404, {"trashed": moved})

    def log_message(self, fmt, *args):
        print("%s %s" % (self.client_address[0], fmt % args), flush=True)


if __name__ == "__main__":
    DATA.mkdir(parents=True, exist_ok=True)
    ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()
