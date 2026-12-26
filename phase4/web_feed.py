"""Loopback WebGL host with a latest-frame slot per browser camera."""

import json
import math
import os
import re
from io import BytesIO
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from threading import Condition, Thread

import numpy as np
from PIL import Image


def decode(data):
    header, pixels = data.split(b"\n", 1)
    meta = json.loads(header)
    if not isinstance(meta, dict) or not re.fullmatch(r"C0[1-8]", meta["camera"]):
        raise ValueError
    if not re.fullmatch(r"[0-9-]{1,64}", meta["run_id"]):
        raise ValueError
    faults = meta.get("faults", {})
    if not isinstance(faults, dict) or any(
        not re.fullmatch(r"C0[1-8]", cam) or kind not in ("Sensor offline", "Link down", "Frozen")
        for cam, kind in faults.items()
    ):
        raise ValueError
    if meta["profile"] not in ("RGB", "PTZ", "Bullet", "Panorama", "Traffic", "Low light", "Thermal proxy"):
        raise ValueError
    for name in ("tick", "sequence"):
        if type(meta[name]) is not int or meta[name] < 0:
            raise ValueError
    if not 0 <= meta["seconds"] < 1e9 or not 0 < meta["hfov_deg"] < 180:
        raise ValueError
    for key, size in (("location_m", 3), ("rotation_xyzw", 4)):
        vector = meta[key]
        if not isinstance(vector, list) or len(vector) != size or not all(map(math.isfinite, vector)):
            raise ValueError
    if not 0.99 < math.hypot(*meta["rotation_xyzw"]) < 1.01:
        raise ValueError
    meta.update(width=640, height=360)
    if meta.get("encoding") == "jpeg":
        with Image.open(BytesIO(pixels), formats=["JPEG"]) as image:
            if image.size != (640, 360):
                raise ValueError
            return meta, np.asarray(image.convert("RGB"))[:, :, ::-1].copy()
    if len(pixels) != 640 * 360 * 3:
        raise ValueError
    rgb = np.frombuffer(pixels, np.uint8).reshape(360, 640, 3)
    return meta, rgb[:, :, ::-1].copy()


def browser_frames(port, centre=None):
    root = Path(".phase4/web")
    origin = os.getenv("NAGAR_PUBLIC_ORIGIN", "").rstrip("/")
    origins = {f"http://127.0.0.1:{port}", f"http://localhost:{port}"}
    if origin:
        if not re.fullmatch(r"https://[a-zA-Z0-9.-]+(:[0-9]+)?", origin):
            raise ValueError("Set NAGAR_PUBLIC_ORIGIN to the HTTPS origin of the host")
        origins.add(origin)
    flags = {"monitor": bool(centre), "compress": bool(origin)}
    index = (root / "index.html").read_bytes().replace(
        b"<head>", f"<head><script>window.nagarFeed={json.dumps(flags)}</script>".encode()
    )
    latest = {}
    ready = Condition()

    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            path = self.path.split("?")[0]
            if path in ("/", "/index.html"):
                data, mime = index, "text/html"
            elif centre and (path in ("/monitor", "/state", "/centre.js", "/centre.css")
                             or path.startswith(("/frame/", "/caption/", "/evidence/"))):
                mime, data = centre.resource("/" if path == "/monitor" else path)
                if data is None:
                    self.send_error(404)
                    return
            elif re.fullmatch(r"/index[.a-z]+", path) and (root / path[1:]).is_file():
                data = (root / path[1:]).read_bytes()
                mime = {"js": "text/javascript", "wasm": "application/wasm", "png": "image/png"}.get(
                    path.rsplit(".", 1)[1], "application/octet-stream"
                )
            else:
                self.send_error(404)
                return
            self.send_response(200)
            self.send_header("Content-Type", mime)
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

        def do_POST(self):
            if self.path != "/frame" or self.headers.get("Origin") not in origins:
                self.send_error(403)
                return
            try:
                size = int(self.headers.get("Content-Length", "0"))
                if not 0 < size <= 640 * 360 * 3 + 4096:
                    raise ValueError
                meta, image = decode(self.rfile.read(size))
            except (ValueError, TypeError, KeyError, OverflowError, OSError, Image.DecompressionBombError):
                self.send_error(400)
                return
            with ready:
                latest[meta["camera"]] = meta, image
                ready.notify()
            orders = centre.orders(meta) if centre else []
            data = json.dumps(dict(run_id=meta["run_id"], tick=meta["tick"], orders=orders,
                                   signals=centre.signals(meta) if centre else [])).encode()
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

        def log_message(self, *args):
            pass

    address = "0.0.0.0" if origin else "127.0.0.1"
    with ThreadingHTTPServer((address, port), Handler) as server:
        Thread(target=server.serve_forever, daemon=True).start()
        print(f"Browser simulation at http://127.0.0.1:{port}", flush=True)
        try:
            while True:
                with ready:
                    ready.wait_for(lambda: bool(latest))
                    batch = list(latest.values())
                    latest.clear()
                yield from sorted(batch, key=lambda frame: frame[0]["seconds"])
        finally:
            server.shutdown()
