#!/usr/bin/env python3
"""
Lightweight Python 3 static-media upload & list server for Cafe Mayra.
Uses only the Python 3 standard library (no pip packages required).

Saves uploaded images directly into:
  /var/www/rajaantawijaya.my.id/project/cafe_mayra/demo/images/

Run manually:
  python3 media_server.py

Or via systemd (recommended):
  ExecStart=/usr/bin/python3 /var/www/rajaantawijaya.my.id/project/cafe_mayra/media_server.py
"""

import base64
import json
import os
import re
import time
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse

IMAGES_DIR = os.environ.get(
    "CAFE_MAYRA_IMAGES_DIR",
    "/var/www/rajaantawijaya.my.id/project/cafe_mayra/demo/images",
)
PUBLIC_BASE_URL = os.environ.get(
    "CAFE_MAYRA_PUBLIC_BASE_URL",
    "https://rajaantawijaya.my.id/project/cafe_mayra/demo/images/",
).rstrip("/") + "/"
HOST = os.environ.get("CAFE_MAYRA_MEDIA_HOST", "127.0.0.1")
PORT = int(os.environ.get("CAFE_MAYRA_MEDIA_PORT", "8787"))
MAX_BYTES = 5 * 1024 * 1024  # 5 MB

ALLOWED_EXTS = {".jpg", ".jpeg", ".png", ".webp", ".gif"}


def _detect_image_ext(data: bytes) -> str:
    if data.startswith(b"\xff\xd8\xff"):
        return ".jpg"
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        return ".png"
    if data.startswith(b"RIFF") and len(data) >= 12 and data[8:12] == b"WEBP":
        return ".webp"
    if data.startswith(b"GIF87a") or data.startswith(b"GIF89a"):
        return ".gif"
    return ""


def _safe_slug(name: str) -> str:
    base = os.path.splitext(os.path.basename(name.strip()))[0]
    slug = re.sub(r"[^a-zA-Z0-9_-]+", "-", base).strip("-_").lower()
    return slug[:48] or "foto"


def _resolve_inside_images(filename: str) -> str | None:
    clean_name = os.path.basename(filename.strip())
    if not clean_name or clean_name in {".", ".."}:
        return None
    root_real = os.path.realpath(IMAGES_DIR)
    target_real = os.path.realpath(os.path.join(root_real, clean_name))
    if not target_real.startswith(root_real + os.sep):
        return None
    return target_real


class MediaHandler(BaseHTTPRequestHandler):
    def _send_cors_headers(self) -> None:
        origin = self.headers.get("Origin", "*")
        self.send_header("Access-Control-Allow-Origin", origin or "*")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "Content-Type")

    def _send_json(self, code: int, payload: dict) -> None:
        body = json.dumps(payload).encode("utf-8")
        self.send_response(code)
        self._send_cors_headers()
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_OPTIONS(self) -> None:
        self.send_response(204)
        self._send_cors_headers()
        self.end_headers()

    def do_GET(self) -> None:
        path = urlparse(self.path).path.rstrip("/")
        if path.endswith("/health"):
            self._send_json(200, {"ok": True, "images_dir": IMAGES_DIR})
            return

        if path.endswith("/list"):
            os.makedirs(IMAGES_DIR, exist_ok=True)
            items = []
            for entry in sorted(
                os.listdir(IMAGES_DIR),
                key=lambda f: os.path.getmtime(os.path.join(IMAGES_DIR, f)),
                reverse=True,
            ):
                ext = os.path.splitext(entry)[1].lower()
                full = os.path.join(IMAGES_DIR, entry)
                if os.path.isfile(full) and ext in ALLOWED_EXTS:
                    items.append(
                        {
                            "filename": entry,
                            "url": f"{PUBLIC_BASE_URL}{entry}",
                            "size": os.path.getsize(full),
                        }
                    )
            self._send_json(200, {"ok": True, "images": items})
            return

        self._send_json(404, {"ok": False, "error": "Not found"})

    def do_POST(self) -> None:
        path = urlparse(self.path).path.rstrip("/")
        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            self._send_json(400, {"ok": False, "error": "Invalid Content-Length"})
            return

        if length <= 0 or length > MAX_BYTES * 2:
            self._send_json(413, {"ok": False, "error": "Payload too large"})
            return

        raw_body = self.rfile.read(length)
        try:
            data = json.loads(raw_body.decode("utf-8"))
        except Exception:
            self._send_json(400, {"ok": False, "error": "Invalid JSON body"})
            return

        if path.endswith("/upload"):
            raw_b64 = str(data.get("data_base64", "")).strip()
            if raw_b64.startswith("data:image/") and "," in raw_b64:
                raw_b64 = raw_b64.split(",", 1)[1]
            if not raw_b64:
                self._send_json(400, {"ok": False, "error": "Missing image data"})
                return

            try:
                img_bytes = base64.b64decode(raw_b64, validate=True)
            except Exception:
                self._send_json(400, {"ok": False, "error": "Invalid base64 image"})
                return

            if len(img_bytes) > MAX_BYTES:
                self._send_json(413, {"ok": False, "error": "Image exceeds 5 MB"})
                return

            ext = _detect_image_ext(img_bytes)
            if not ext:
                self._send_json(
                    400,
                    {"ok": False, "error": "Unsupported image format (use JPG/PNG/WEBP/GIF)"},
                )
                return

            os.makedirs(IMAGES_DIR, exist_ok=True)
            slug = _safe_slug(str(data.get("filename", "foto")))
            unique = f"{slug}-{int(time.time())}-{uuid.uuid4().hex[:6]}{ext}"
            target_path = _resolve_inside_images(unique)
            if not target_path:
                self._send_json(400, {"ok": False, "error": "Invalid target filename"})
                return

            with open(target_path, "wb") as f:
                f.write(img_bytes)
            os.chmod(target_path, 0o644)

            self._send_json(
                200,
                {
                    "ok": True,
                    "filename": unique,
                    "url": f"{PUBLIC_BASE_URL}{unique}",
                },
            )
            return

        if path.endswith("/delete"):
            filename = str(data.get("filename", "")).strip()
            target_path = _resolve_inside_images(filename)
            if not target_path:
                self._send_json(400, {"ok": False, "error": "Invalid filename"})
                return
            if os.path.isfile(target_path):
                os.remove(target_path)
            self._send_json(200, {"ok": True})
            return

        self._send_json(404, {"ok": False, "error": "Not found"})

    def log_message(self, format: str, *args) -> None:
        return


def main() -> None:
    os.makedirs(IMAGES_DIR, exist_ok=True)
    server = ThreadingHTTPServer((HOST, PORT), MediaHandler)
    print(f"Cafe Mayra Media Server listening on http://{HOST}:{PORT} -> {IMAGES_DIR}")
    server.serve_forever()


if __name__ == "__main__":
    main()
