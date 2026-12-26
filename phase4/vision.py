from pathlib import Path

from ultralytics import YOLO
from ultralytics.trackers.byte_tracker import BYTETracker
from ultralytics.utils import ROOT, YAML, IterableSimpleNamespace

from .agents import Temporal, Track
from .scene import Scene
from .threats import Threats

CONFIG = IterableSimpleNamespace(**YAML.load(ROOT / "cfg/trackers/bytetrack.yaml"))


def posture(keypoints):
    """COCO shoulder and hip pairs. Ignore missing or uncertain joints."""
    joints = keypoints[[5, 6, 11, 12]]
    if min(joints[:, 2]) < 0.5:
        return None
    dx, dy = joints[:2, :2].mean(axis=0) - joints[2:, :2].mean(axis=0)
    if abs(dx) > max(8, 1.5 * abs(dy)):
        return "prone"
    if abs(dy) > max(8, 1.5 * abs(dx)):
        return "upright"
    return None


class Models:
    def __init__(self, directory: Path, pose=False, fire=None):
        self.models = {"objects": YOLO(directory / "yolo11n.pt")}
        if pose:
            self.models["pose"] = YOLO(directory / "yolo11n-pose.pt")
        if fire:
            self.models["fire"] = YOLO(fire)
            if not {"fire", "smoke"} & {
                n.lower() for n in self.models["fire"].names.values()
            }:
                raise ValueError("Fire checkpoint must provide fire or smoke labels")

    def detect(self, image):
        for name, model in self.models.items():
            classes = [0, 1, 2, 3, 5, 7, 24, 26, 28] if name == "objects" else None
            result = model.predict(
                image,
                verbose=False,
                conf=0.45 if name == "fire" else 0.1,
                classes=classes,
                imgsz=320 if name == "fire" else 640,
            )[0]
            yield name, result.cpu().numpy()


class Camera:
    def __init__(self, max_gap=1.0):
        self.max_gap = max_gap
        self.trackers = {}
        self.temporal = Temporal()
        self.view = None
        self.last = -1

    def process(self, meta, detections, image):
        view = (meta["rotation_xyzw"], meta["hfov_deg"], meta["profile"])
        if self.view != view or meta["seconds"] - self.last > self.max_gap:
            self.trackers.clear()
            self.threats = Threats()
            self.scene = Scene()
            self.causes = []
            self.temporal = Temporal(self.max_gap)
        self.view, self.last = view, meta["seconds"]
        tracks = []
        for name, result in detections:
            if name not in self.trackers:
                self.trackers[name] = BYTETracker(CONFIG)
            for row in self.trackers[name].update(result.boxes):
                ident, score, cls, idx = row[4:]
                label = result.names[int(cls)].lower()
                if name == "pose":
                    label = posture(result.keypoints.data[int(idx)])
                    if not label:
                        continue

                if name == "fire" and label not in ("fire", "smoke"):
                    continue
                tracks.append(Track(int(ident), label, row[:4].tolist(), float(score)))
        extra, events = self.scene.inspect(meta, image, tracks)
        events.extend(self.threats.update(meta, tracks + extra))
        events.extend(self.temporal.update(meta, tracks))
        # Avoid separate stalled-car alerts for a visible crash or traffic jam.
        from math import dist

        self.causes = [(s, p) for s, p in self.causes if self.last - s < 9]
        self.causes.extend(
            (self.last, p)
            for kind, _, p, _ in events
            if p
            and kind
            in {
                "collision",
                "pedestrian_collision",
                "pileup",
                "vehicle_fire",
                "congestion",
            }
        )
        events = [
            e
            for e in events
            if not (
                e[0] in {"stalled_car", "stopped_vehicle"}
                and e[2]
                and any(dist(e[2], p) < 12 for _, p in self.causes)
            )
        ]
        return tracks, events
