"""Camera-local temporal reasoning and a shared incident board."""

from dataclasses import dataclass, field
from math import dist, radians, tan
from uuid import uuid4

from scipy.spatial.transform import Rotation


@dataclass
class Track:
    id: int
    label: str
    box: list[float]
    score: float
    global_id: str | None = None


def ground(meta, box):
    """Intersect a bottom-centre pixel ray with Godot's street plane."""
    left, _, right, bottom = box
    w, h = meta["width"], meta["height"]
    f = w / (2 * tan(radians(meta["hfov_deg"]) / 2))
    ray = [(left + right - w) / (2 * f), (h / 2 - bottom) / f, -1]
    dx, dy, dz = Rotation.from_quat(meta["rotation_xyzw"]).apply(ray)
    x, y, z = meta["location_m"]
    if dy >= 0 or -y / dy > 120:
        return None
    return (float(x - dx * y / dy), float(z - dz * y / dy))


class Temporal:
    def __init__(self, max_gap=1.0):
        self.max_gap = max_gap
        self.history = {}
        self.upright = {}
        self.falling = set()

    def update(self, meta, tracks):
        now = meta["seconds"]
        self.upright = {i: t for i, t in self.upright.items() if now - t <= 4}
        seen = {}
        falling = set()
        events = []
        for track in tracks:
            if track.label == "upright":
                self.upright[track.id] = now
                continue
            if track.label == "prone":
                if track.id not in self.upright and track.id not in self.falling:
                    continue
                falling.add(track.id)
            key = (track.id, track.label)
            point = ground(meta, track.box)
            start, last, anchor, count, total = self.history.get(
                key, (now, now, point, 0, 0)
            )
            if now - last > self.max_gap or (point and anchor and dist(point, anchor) > 2):
                start, anchor, count, total = now, point, 0, 0
            if (point is None) != (anchor is None):
                start, anchor, count, total = now, point, 0, 0
            count += 1
            total += track.score
            seen[key] = start, now, anchor, count, total
            if track.label in ("fire", "smoke", "prone"):
                kind = "possible_fall" if track.label == "prone" else track.label
                delay = 1 if kind == "possible_fall" else 0.4
            elif track.label in ("car", "bus", "truck", "motorcycle") and point:
                kind, delay = "stopped_vehicle", 20
            else:
                continue
            if count >= 3 and now - start >= delay:
                events.append((kind, track, point, total / count))
        self.history = seen
        self.falling = falling
        return events


@dataclass
class Incident:
    kind: str
    location: tuple | None
    last: float
    id: str = field(default_factory=lambda: uuid4().hex)
    votes: dict = field(default_factory=dict)
    announced: set = field(default_factory=set)
    boxes: dict = field(default_factory=dict)
    labels: dict = field(default_factory=dict)
    requests: dict = field(default_factory=dict)


FIRE_LEVEL = {"smoke": 1, "fire": 2, "vehicle_fire": 3, "building_fire": 3}


class Board:
    """Neighbour inboxes and central correlation for a single simulation run."""

    def __init__(self, neighbours):
        self.neighbours = neighbours
        self.active = []
        self.inboxes = {cam: set() for cam in neighbours}

    def expire(self, now):
        self.active = [i for i in self.active if now - i.last <= 4]
        ids = {i.id for i in self.active}
        for inbox in self.inboxes.values():
            inbox.intersection_update(ids)

    def receive(self, meta):
        """A peer acknowledges a request only when it processes a fresh frame."""
        cam, now = meta["camera"], meta["seconds"]
        for incident in self.active:
            request = incident.requests.get(cam)
            if request and now >= request[1]:
                sender, _ = incident.requests.pop(cam)
                yield dict(id=incident.id, sender=cam, recipients=[sender],
                           kind=incident.kind, seconds=now, action="received")

    def report(self, meta, kind, track, point, score):
        cam, now = meta["camera"], meta["seconds"]
        self.expire(now)
        for incident in self.active:
            related = (
                kind in FIRE_LEVEL
                and incident.kind in FIRE_LEVEL
                and kind != incident.kind
            )
            if (incident.kind != kind and not related) or abs(now - incident.last) > 4:
                continue
            if cam in incident.votes:
                # Flames rise and change size. Match overlapping regions within a
                # stationary view before projecting their bottoms to the ground.
                if kind.endswith("fire") or kind == "smoke":
                    a, b = track.box, incident.boxes[cam]
                    if min(a[2], b[2]) > max(a[0], b[0]) and min(a[3], b[3]) > max(
                        a[1], b[1]
                    ):
                        break
                if related or incident.votes[cam][0] != track.id:
                    continue
            elif incident.id not in self.inboxes[cam]:
                continue
            if point is None or incident.location is None:
                if cam not in incident.votes:
                    continue
            else:
                # Two viewpoints can place the base of the same flame at
                # opposite ends of a vehicle. Keep the tighter gate for other events.
                vehicle_peer = cam not in incident.votes and kind == incident.kind == "vehicle_fire"
                if dist(point, incident.location) > (8 if vehicle_peer else 6):
                    continue
            break
        else:
            incident = Incident(kind, point, now)
            self.active.append(incident)

        observed = kind
        upgrade = FIRE_LEVEL.get(kind, 0) > FIRE_LEVEL.get(incident.kind, 0)
        if upgrade:
            incident.kind = kind
            incident.location = point
        incident.labels[cam] = observed
        kind = incident.kind
        incident.last = max(now, incident.last)
        incident.boxes[cam] = track.box
        incident.votes[cam] = (track.id, score, now)
        if cam in incident.announced and not upgrade:
            return None
        incident.announced.add(cam)
        notified = []
        for peer in self.neighbours[cam]:
            inbox = self.inboxes[peer]
            if peer not in incident.announced and (incident.id not in inbox or upgrade):
                incident.requests[peer] = (cam, now)
                notified.append(peer)
            inbox.add(incident.id)
        window = 6 if kind in FIRE_LEVEL else 4
        votes = {c: v for c, v in incident.votes.items() if incident.last - v[2] <= window}
        labels = {c: incident.labels[c] for c in votes}
        conflict = {"vehicle_fire", "building_fire"}.issubset(labels.values())
        if conflict:
            kind = "fire"
        confirmed = len(votes) >= 2
        # Rank for review, not a calibrated probability.
        confidence = min(
            1, sum(v[1] for v in votes.values()) / len(votes) + 0.1 * (len(votes) - 1)
        )
        return {
            "id": incident.id,
            "update": upgrade,
            "kind": kind,
            "run_id": meta["run_id"],
            "camera": cam,
            "tick": meta["tick"],
            "seconds": now,
            "track": track.id,
            "global_id": track.global_id,
            "box": track.box,
            "location_xz": point,
            "notified": notified,
            "sources": sorted(votes),
            "observations": labels,
            "conflict": conflict,
            "status": "corroborated" if confirmed else "candidate",
            "priority": "high"
            if confirmed
            or kind.endswith("fire")
            or kind in {"collision", "pileup", "pedestrian_collision"}
            else "review",
            "confidence": round(confidence, 3),
        }
