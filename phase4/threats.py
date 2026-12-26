"""Review candidates from local observations in the default Nagar street grid."""

from itertools import combinations, pairwise
from math import dist, hypot

from .agents import ground

VEHICLES = {"car", "truck", "motorcycle", "bus"}
BAGS = {"backpack", "handbag", "suitcase"}


def lane(point):
    x, z = (v - round(v / 96) * 96 for v in point)
    if abs(x) > 14 and abs(z) < 9:
        return 0, z
    if abs(z) > 14 and abs(x) < 9:
        return 1, -x
    return None


def movement(path, seconds):
    t, p = path[-1]
    start, q = next((s, q) for s, q in path if t - s <= seconds)
    if start == t and len(path) > 1:
        start, q = path[-2]
    if t - start < 0.25:
        return (0, 0)
    return tuple((a - b) / (t - start) for a, b in zip(p, q))


def converging(p, v, q, w):
    # Constant-velocity closest approach in metres and simulated seconds.
    dx, dz = q[0] - p[0], q[1] - p[1]
    vx, vz = v[0] - w[0], v[1] - w[1]
    relative = vx * vx + vz * vz
    if relative < 36 or hypot(dx, dz) < 5:
        return False
    t = (dx * vx + dz * vz) / relative
    return 0.4 <= t <= 2 and hypot(dx - vx * t, dz - vz * t) < 1.8


def unique(items):
    kept = []
    for item in sorted(items, key=lambda pair: pair[0].id):
        if all(dist(item[1], other[1]) > 2.6 for other in kept):
            kept.append(item)
    return kept


class Threats:
    def __init__(self):
        self.paths = {}
        self.since = {}
        self.attended = {}
        self.crossings = {}
        self.sent = {}
        self.person_ids = set()

    def update(self, meta, tracks):
        now = meta["seconds"]
        observations = [
            (t, p) for t in tracks if (p := ground(meta, t.box)) is not None
        ]
        cars = unique([(t, p) for t, p in observations if t.label in VEHICLES])
        people = [(t, p) for t, p in observations if t.label == "person"]
        barriers = [p for t, p in observations if t.label == "barrier"]
        current = cars + people + [(t, p) for t, p in observations if t.label in BAGS]
        seen = set()
        events = []
        self.paths = {
            i: path for i, path in self.paths.items() if now - path[-1][0] <= 1
        }
        self.attended = {i: t for i, t in self.attended.items() if i in self.paths}
        self.crossings = {i: t for i, t in self.crossings.items() if i in self.paths}
        self.sent = {k: t for k, t in self.sent.items() if now - t < 4}

        def flag(kind, obj, delay=0, group=False):
            t, p = obj
            key = (kind, 0 if group else t.id)
            seen.add(key)
            if now - self.since.setdefault(key, now) + 1e-6 >= delay:
                if key not in self.sent:
                    events.append((kind, t, p, t.score))
                self.sent[key] = now

        # Recover short broken pedestrian tracks only when the match is unambiguous.
        occupied = {t.id for t, p in current}
        for t, p in people:
            if t.id in self.paths:
                continue
            matches = [
                i
                for i, path in self.paths.items()
                if i not in occupied
                and i in self.person_ids
                and dist(path[-1][1], p) < 6 * (now - path[-1][0]) + 0.4
            ]
            if len(matches) == 1:
                self.paths[t.id] = self.paths.pop(matches[0])
        self.person_ids = (self.person_ids & self.paths.keys()) | {
            t.id for t, p in people
        }
        speeds = {}
        for t, p in current:
            path = self.paths.setdefault(t.id, [])
            path.append((now, p))
            while now - path[0][0] > 9:
                path.pop(0)
            v = movement(path, 0.65)
            speed = hypot(*v)
            speeds[t.id] = speed
            if t.label in BAGS:
                if any(dist(q, p) < 2.5 for _, q in people):
                    self.attended[t.id] = now
                elif (
                    t.id in self.attended
                    and now - self.attended[t.id] >= 3
                    and dist(path[0][1], p) < 1
                ):
                    flag("unattended_bag", (t, p))
            elif t.label == "person":
                for b in barriers:
                    if dist(p, b) < 3:
                        side = self.crossings.setdefault(t.id, p[0] - b[0])
                        if side * (p[0] - b[0]) < -0.25:
                            flag("restricted_entry", (t, p))
                if len(path) > 4:
                    travel = sum(dist(a[1], b[1]) for a, b in pairwise(path))
                    if (
                        now - path[0][0] >= 3
                        and travel > 9
                        and travel > 3 * dist(path[0][1], p)
                    ):
                        flag("erratic_walking", (t, p), 0.3)
            else:
                road = lane(p)
                if road:
                    axis, offset = road
                    if (
                        1 < abs(offset) < 7
                        and v[axis] * offset > 0
                        and 5 < abs(v[axis]) < 34
                    ):
                        flag("wrong_way", (t, p), 0.15)
                    elif 17 < speed < 34:
                        flag("speeding", (t, p), 0.15)
                    if speed < 0.6 and abs(offset) > 6.8:
                        flag("illegal_parking", (t, p), 4)
                    elif (
                        speed < 0.6
                        and abs(offset) < 6.8
                        and min(abs(p[axis] % 96), 96 - p[axis] % 96) > 27
                    ):
                        flag("stalled_car", (t, p), 5)
                earlier = [s for s in path if 0.6 <= now - s[0] <= 1.4]
                if earlier and 8 < hypot(*movement(earlier, 0.8)) < 34 and speed < 3:
                    flag("sudden_braking", (t, p))

        moving = [(t, p, movement(self.paths[t.id], 0.9)) for t, p in cars
                  if 3 < speeds[t.id] < 34 and len(self.paths[t.id]) >= 3]
        for (a, p, v), (b, q, w) in combinations(moving, 2):
            if converging(p, v, q, w):
                flag("collision_risk", (a, p), 0.15)

        stopped = [
            (t, p)
            for t, p in cars
            if speeds[t.id] < 1 and now - self.paths[t.id][0][0] >= 0.3
        ]
        for t, p in stopped:
            road = lane(p)
            near = [
                (a, b)
                for a, b in stopped
                if dist(p, b) < 11
                and road
                and lane(b)
                and abs(road[1] - lane(b)[1]) < 1.6
                and road[0] == lane(b)[0]
            ]
            if sum(2.6 < dist(p, q) < 5.4 for _, q in near) >= 2:
                flag("pileup", (t, p), 0.5, True)
            elif any(3.3 < dist(p, q) < 5.2 for _, q in near) and lane(p):
                flag("collision", (t, p), 0.5, True)
            for person, q in people:
                if dist(p, q) < 3.5 and lane(q) and abs(lane(q)[1]) < 7:
                    flag("pedestrian_collision", (person, q), 0.3)
            if sum(dist(p, q) < 25 for _, q in stopped) >= 5:
                flag("congestion", (t, p), 3, True)

        for t, p in people:
            group = [(a, q) for a, q in people if dist(p, q) < 8]
            if len(group) < 4:
                continue
            # Exclude straight queues using spread perpendicular to the longest axis.
            a, b = max(
                combinations([q for _, q in group], 2), key=lambda pair: dist(*pair)
            )
            spread = max(
                abs((q[0] - a[0]) * (b[1] - a[1]) - (q[1] - a[1]) * (b[0] - a[0]))
                for _, q in group
            )
            if spread > 1.1 * dist(a, b):
                rushing = sum(2.4 < speeds[m.id] < 7 for m, _ in group)
                if rushing >= 3:
                    # Panic scatters people. A group moving together can be a queue.
                    dx = [movement(self.paths[m.id], 0.65)[0] for m, _ in group]
                    middle = sum(q[0] for _, q in group) / len(group)
                    if (
                        sum((q[0] - middle) * v > 1 for (_, q), v in zip(group, dx))
                        >= 3
                    ):
                        flag("panic", (t, p), 0, True)
                elif rushing <= 1:
                    flag("crowd", (t, p), 0.3, True)
        self.since = {key: t for key, t in self.since.items() if key in seen}
        return events
