"""Short-lived associations between simulated CCTV observations."""

from dataclasses import dataclass
from math import dist, hypot

import cv2
import numpy as np
from scipy.optimize import linear_sum_assignment

from .agents import ground

# A procedural car can alternate between car, truck and bus labels.
GROUPS = {
    "person": "person",
    "car": "motor",
    "truck": "motor",
    "bus": "motor",
    "motorcycle": "motorcycle",
    "bicycle": "bicycle",
}
TTL = 6.0
LIMIT = 0.68
MARGIN = 0.08


def appearance(image, box):
    x, y, right, bottom = box
    h, w = image.shape[:2]
    dx, dy = (right - x) * 0.15, (bottom - y) * 0.12
    crop = image[
        max(0, int(y + dy)) : min(h, max(0, int(bottom - dy))),
        max(0, int(x + dx)) : min(w, max(0, int(right - dx))),
    ]
    if min(crop.shape[:2]) < 6:
        return None
    hsv = cv2.cvtColor(cv2.resize(crop, (24, 32)), cv2.COLOR_BGR2HSV)
    hue, sat, value = cv2.split(hsv)
    # Neutral colours have unreliable hue. Compare them by brightness instead.
    bins = np.where(
        (sat < 54) | (value < 40), 12 + value // 64, ((hue + 7) % 180) // 15
    )
    return np.sqrt(np.bincount(bins.ravel(), minlength=16) / bins.size)


@dataclass
class Observation:
    camera: str
    local: int
    group: str
    time: float
    point: tuple | None
    color: np.ndarray | None
    velocity: tuple = (0.0, 0.0)


def cost(old, new):
    dt = new.time - old.time
    if old.group != new.group or dt < -0.35 or dt > TTL:
        return 1.0
    if old.point is None or new.point is None or old.color is None or new.color is None:
        return 1.0
    pedestrian = new.group == "person"
    speed = 6 if pedestrian else 32
    tolerance = 2 if pedestrian else 5
    if dist(old.point, new.point) > tolerance + speed * abs(dt):
        return 1.0
    predicted = tuple(x + v * dt for x, v in zip(old.point, old.velocity))
    residual = dist(predicted, new.point) / (tolerance + abs(dt) * speed * 0.4)
    color = float(np.linalg.norm(old.color - new.color)) / 2**0.5
    if color > 0.52 or residual > 1:
        return 1.0
    return 0.36 * residual + 0.55 * color / 0.52 + 0.09 * abs(dt) / TTL


class Registry:
    def __init__(self, graph):
        self.graph = graph
        self.run = None
        self.identities = {}
        self.views = {}
        self.serial = 0

    def update(self, meta, image, tracks):
        cam, now = meta["camera"], meta["seconds"]
        if self.run != meta["run_id"]:
            self.run = meta["run_id"]
            self.identities.clear()
            self.views.clear()
            self.serial = 0
        view = (
            meta["location_m"],
            meta["rotation_xyzw"],
            meta["hfov_deg"],
            meta["profile"],
        )
        previous, last = self.views.get(cam, (None, -1))
        self.views[cam] = (view, now)
        reset = previous != view or now - last > 1 or now <= last
        bound = {}
        for gid, history in list(self.identities.items()):
            for source, obs in list(history.items()):
                if now - obs.time > TTL or (cam == source and reset):
                    del history[source]
            if not history:
                del self.identities[gid]
            elif cam in history and 0 <= now - history[cam].time <= 1:
                bound[history[cam].local] = gid

        pending = []
        taken = set()
        for track in tracks:
            if track.label not in GROUPS:
                continue
            obs = Observation(
                cam,
                track.id,
                GROUPS[track.label],
                now,
                ground(meta, track.box),
                appearance(image, track.box),
            )
            gid = bound.get(track.id)
            # Local IDs are recycled on tracker resets and can change class.
            if gid and self.identities[gid][cam].group != obs.group:
                del self.identities[gid][cam]
                if not self.identities[gid]:
                    del self.identities[gid]
                gid = None
            if gid and gid not in taken:
                old = self.identities[gid][cam]
                dt = now - old.time
                if old.point and obs.point and dt > 0:
                    v = tuple((a - b) / dt for a, b in zip(obs.point, old.point))
                    if hypot(*v) < (7 if obs.group == "person" else 35):
                        obs.velocity = tuple(
                            0.6 * a + 0.4 * b for a, b in zip(v, old.velocity)
                        )
                self.identities[gid][cam] = obs
                track.global_id = gid
                taken.add(gid)
            else:
                pending.append((track, obs))
        if not pending:
            return []
        candidates = []
        for gid, history in self.identities.items():
            if gid in taken or (cam in history and now - history[cam].time < 1):
                continue
            peers = [o for c, o in history.items() if c in self.graph[cam]]
            if peers:
                candidates.append((gid, max(peers, key=lambda o: o.time)))
        # A private unmatched column lets each track decline every possible match.
        matrix = np.full((len(pending), len(candidates) + len(pending)), LIMIT)
        for i, (_, obs) in enumerate(pending):
            for j, (_, old) in enumerate(candidates):
                matrix[i, j] = cost(old, obs)
        links = []
        for i, j in zip(*linear_sum_assignment(matrix)):
            track, obs = pending[i]
            score = matrix[i, j]
            # Both the destination and the source must have a clear winner.
            if (
                j < len(candidates)
                and score + MARGIN < np.delete(matrix[i], j).min()
                and score + MARGIN < np.delete(matrix[:, j], i).min(initial=1.0)
            ):
                gid, old = candidates[j]
                links.append(
                    {
                        "run_id": self.run,
                        "global_id": gid,
                        "label": track.label,
                        "source": old.camera,
                        "source_track": old.local,
                        "camera": cam,
                        "track": track.id,
                        "tick": meta["tick"],
                        "seconds": now,
                        "gap": round(now - old.time, 3),
                        "distance_cost": round(float(score), 3),
                    }
                )
            else:
                self.serial += 1
                gid = f"G{self.serial:04}"
                self.identities[gid] = {}
            track.global_id = gid
            self.identities[gid][cam] = obs
        return links
