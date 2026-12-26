"""Loopback-only operator console with bounded previews and a read-only evidence API."""

import json
import re
import time
from collections import deque
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from threading import Lock, Thread

import cv2


class Centre:
    def __init__(self, folder, port):
        self.folder = folder
        self.lock = Lock()
        self.frames = {}
        self.detections = deque(maxlen=500)
        self.cameras = {}
        self.faults = {}
        self.events = deque(maxlen=200)
        self.links = deque(maxlen=30)
        self.messages = deque(maxlen=80)
        self.run = None
        self.mode = "Starting"
        self.web_port = None
        self.models = []
        log = folder / "alerts.jsonl"
        if log.exists():
            with log.open() as file:
                for line in deque(file, maxlen=200):
                    self.events.appendleft(json.loads(line))
        owner = self

        class Handler(BaseHTTPRequestHandler):
            def do_GET(self):
                path = self.path.split("?")[0]
                mime, data = owner.resource(path)
                if data is None:
                    self.send_error(404)
                    return
                self.send_response(200)
                self.send_header("Content-Type", mime)
                self.send_header("Cache-Control", "no-store")
                self.send_header("Content-Length", str(len(data)))
                self.send_header("X-Content-Type-Options", "nosniff")
                self.end_headers()
                try:
                    self.wfile.write(data)
                except (BrokenPipeError, ConnectionResetError):
                    pass

            def log_message(self, *args):
                pass

        self.server = ThreadingHTTPServer(("127.0.0.1", port), Handler)
        Thread(target=self.server.serve_forever, daemon=True).start()
        print(
            f"Command centre at http://127.0.0.1:{self.server.server_port}", flush=True
        )

    def resource(self, path):
        if path == "/simulation.jpg":
            frame = self.folder.parent / "feeds" / "simulation.jpg"
            return "image/jpeg", frame.read_bytes() if frame.exists() else None
        if path in ("/", "/simulation.html", "/centre.css", "/centre.js"):
            name = "index.html" if path == "/" else path[1:]
            mime = {"html": "text/html", "js": "text/javascript", "css": "text/css"}[
                name.split(".")[-1]
            ]
            return mime + "; charset=utf-8", (
                Path(__file__).parent / "web" / name
            ).read_bytes()
        if path == "/state":
            with self.lock:
                return "application/json", json.dumps(
                    {
                        "cameras": self.cameras,
                        "detections": list(self.detections),
                        "events": list(self.events),
                        "links": list(self.links),
                        "messages": list(self.messages),
                        "faults": self.faults,
                        "mode": self.mode,
                        "web_port": self.web_port,
                        "models": self.models,
                        "run": self.run,
                        "now": time.time(),
                    }
                ).encode()
        if re.fullmatch("/frame/C0[1-8]", path):
            return "image/jpeg", self.frames.get(path[-3:])
        if re.fullmatch(
            r"/caption/[a-f0-9]{32}-C0[1-8](?:-[0-9]+-[a-z_]+)?\.jpg", path
        ):
            caption = (self.folder / path.split("/")[-1]).with_suffix(".txt")
            return (
                "text/plain; charset=utf-8",
                caption.read_bytes()
                if caption.is_file() and not caption.is_symlink()
                else b"",
            )
        if re.fullmatch(
            r"/evidence/[a-f0-9]{32}-C0[1-8](?:-[0-9]+-[a-z_]+)?\.jpg", path
        ):
            file = self.folder / path.split("/")[-1]
            if file.is_file() and not file.is_symlink():
                return "image/jpeg", file.read_bytes()
        return None, None

    def observe(self, meta, image, tracks, insights, links=(), messages=()):
        scale = 960 / image.shape[1]
        preview = cv2.resize(image, (960, round(image.shape[0] * scale)))
        for track in tracks:
            x, y, r, b = [round(v * scale) for v in track.box]
            cv2.rectangle(preview, (x, y), (r, b), (181, 232, 78), 1)
            cv2.putText(
                preview,
                f"{track.label} {track.global_id or track.id}",
                (x, max(12, y - 4)),
                0,
                0.42,
                (181, 232, 78),
                1,
                cv2.LINE_AA,
            )
        encoded = cv2.imencode(".jpg", preview, [cv2.IMWRITE_JPEG_QUALITY, 82])[
            1
        ].tobytes()
        with self.lock:
            if meta["run_id"] != self.run:
                self.cameras.clear()
                self.frames.clear()
                self.detections.clear()
                self.links.clear()
                self.messages.clear()
                self.run = meta["run_id"]
                self.faults = {
                    c: f for c, f in self.faults.items() if f["run_id"] == self.run
                }
            cam = meta["camera"]
            if "faults" in meta:
                self.faults = {
                    camera: dict(camera=camera, kind=kind, run_id=self.run)
                    for camera, kind in meta["faults"].items()
                }
            self.links.extendleft(links)
            self.messages.extendleft(messages)
            self.frames[cam] = encoded
            for track in tracks:
                self.detections.appendleft(dict(
                    camera=cam,
                    tick=meta["tick"],
                    seconds=meta["seconds"],
                    label=track.label,
                    track=track.id,
                    global_id=track.global_id,
                    score=round(track.score, 3),
                ))
            self.cameras[cam] = dict(
                updated=time.time(),
                tick=meta["tick"],
                seconds=meta["seconds"],
                count=len(tracks),
                ids=[t.global_id for t in tracks if t.global_id],
                **insights,
            )

    def fault(self, event):
        with self.lock:
            if event["kind"] == "feed_restored":
                self.faults.pop(event["camera"], None)
            else:
                self.faults[event["camera"]] = event

    def orders(self, meta):
        with self.lock:
            return [
                {key: event[key] for key in ("run_id", "id", "unit", "location_xz", "seconds")}
                for event in self.events
                if event["run_id"] == meta["run_id"] and event.get("unit")
                and event.get("location_xz") and event["status"] == "corroborated"
                and 0 <= meta["seconds"] - event["seconds"] <= 8
            ]

    def alert(self, event):
        with self.lock:
            self.events.appendleft(event)
            message = dict(id=event["id"], sender=event["camera"],
                           seconds=event["seconds"], kind=event["kind"])
            if event["notified"]:
                self.messages.appendleft(dict(message, action="check", recipients=event["notified"]))
            peers = [c for c in event["sources"] if c != event["camera"]]
            if peers:
                self.messages.appendleft(dict(message, action="matched", recipients=peers))

    def signals(self, meta):
        with self.lock:
            seen = set()
            active = []
            for event in self.events:
                if event["run_id"] != meta["run_id"] or event["id"] in seen:
                    continue
                if not 0 <= meta["seconds"] - event["seconds"] <= 12:
                    continue
                seen.add(event["id"])
                active.append({key: event[key] for key in (
                    "id", "kind", "sources", "priority", "seconds", "notified", "status"
                )})
                if len(active) == 8:
                    break
            return active
