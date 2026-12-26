"""Pixel cues specific to the materials and road geometry of the Nagar simulation."""

import itertools
from math import dist, radians, tan

import cv2
import numpy as np
from scipy.spatial.transform import Rotation

from .agents import Track, ground
from .threats import VEHICLES, lane


def flame_source(point, near_vehicle):
    # In Nagar, vehicle fires start on carriageways and building fires off-road.
    road = lane(point) if point is not None else None
    if near_vehicle or (road and abs(road[1]) < 6.8):
        return "vehicle_fire"
    if point is None or road:
        return "fire"
    return "building_fire"


def project(meta, points):
    rel = np.asarray(points) - meta["location_m"]
    x, y, z = Rotation.from_quat(meta["rotation_xyzw"]).inv().apply(rel).T
    f = meta["width"] / (2 * tan(radians(meta["hfov_deg"]) / 2))
    u = meta["width"] / 2 + f * x / np.maximum(-z, 0.1)
    v = meta["height"] / 2 - f * y / np.maximum(-z, 0.1)
    return np.column_stack((u, v, -z))


def regions(mask, area):
    for contour in cv2.findContours(mask, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)[
        0
    ]:
        if cv2.contourArea(contour) >= area:
            yield cv2.boundingRect(contour)


def lights(meta, hsv):
    # Compare visible red lenses with the normal default green phase.
    seconds = meta["seconds"]
    lenses = []
    for i in range(-1, 2):
        for j in range(-1, 2):
            if (i, j) == (1, 0):
                continue
            for dx, dz in [(1, 0), (-1, 0), (0, 1), (0, -1)]:
                phase = (seconds + (i + 2 * j) * 9) % 66 - (0 if dx else 25)
                if not 1 < phase < 15:
                    continue
                x, z = 96 * i + 12.29 * dx - 3.2 * dz, 96 * j + 12.29 * dz + 3.2 * dx
                if (meta["location_m"][0] - x) * dx + (
                    meta["location_m"][2] - z
                ) * dz > 2:
                    lenses.append([x, 5.05, z])
    if not lenses:
        return
    for u, v, depth in project(meta, lenses):
        if not 3 < depth < 60:
            continue
        x, y = int(u), int(v)
        r = max(2, int(meta["width"] * 0.09 / depth))
        if not (r < x < meta["width"] - r and r < y < meta["height"] - r):
            continue
        patch = hsv[y - r : y + r, x - r : x + r]
        if np.mean(cv2.inRange(patch, (0, 135, 185), (10, 255, 255))) > 70:
            yield [x - r, y - r, x + r, y + r]


class Scene:
    def __init__(self):
        self.since = {}
        self.motion = []
        self.last_hot = None
        self.flames = []
        self.recent_cars = []
        self.walkers = []
        self.approaches = []

    def inspect(self, meta, image, tracks):
        events, extra, seen = [], [], set()
        now = meta["seconds"]
        hsv = cv2.cvtColor(image, cv2.COLOR_BGR2HSV)
        small = cv2.resize(hsv, (640, 360), interpolation=cv2.INTER_NEAREST)
        sx, sy = meta["width"] / 640, meta["height"] / 360

        def box(x, y, w, h):
            return [x * sx, y * sy, (x + w) * sx, (y + h) * sy]

        def flag(kind, rect, delay=0.35):
            if kind in seen:
                return
            seen.add(kind)
            if now - self.since.setdefault(kind, now) >= delay:
                obj = Track(-1, kind, rect, 0.55)
                events.append((kind, obj, ground(meta, rect), obj.score))

        self.recent_cars = [(s, t) for s, t in self.recent_cars if now - s < 2]
        self.recent_cars.extend((now, t) for t in tracks if t.label in VEHICLES)
        self.walkers = [(s, p) for s, p in self.walkers if now - s < 1.4]
        self.walkers.extend(
            (now, p)
            for t in tracks
            if t.label == "person" and (p := ground(meta, t.box)) and lane(p)
        )
        patches = self.painted_motion(meta, small, box, flag)
        self.approaches = [(s, q) for s, q in self.approaches if now - s < 1.2]
        for rect, p in patches:
            if any(dist(p, q) < 2 for _, q in self.approaches):
                flag("pedestrian_collision", rect, 0.15)
        for rect, p in patches:
            close = [q for _, q in patches if 2 < dist(p, q) < 5.4]
            if len(close) >= 2 and dist(close[0], close[1]) > 7:
                flag("pileup", rect, 0.6)
        for rect in lights(meta, hsv):
            flag("signal_failure", rect, 1)
        water = cv2.inRange(small, (92, 85, 105), (104, 174, 222))
        for x, y, w, h in regions(water, 3500):
            if y + h > 175 and w > 100:
                flag("flood", box(x, y, w, h))

        orange = cv2.inRange(small, (3, 150, 185), (12, 255, 255))
        white = cv2.inRange(small, (0, 0, 184), (179, 58, 255))
        joined = cv2.morphologyEx(orange, cv2.MORPH_CLOSE, np.ones((12, 9), np.uint8))
        for x, y, w, h in regions(joined, 250):
            if w < 2 * h or w < 45:
                continue
            stripe = white[y : y + h, x : x + w]
            if stripe.mean() < 15 or orange[y : y + h, x : x + w].mean() < 72:
                continue
            rect = box(x, y, w, h)
            point = ground(meta, rect)
            if point and abs(point[1] - round(point[1] / 96) * 96) > 7.3:
                extra.append(Track(-2, "barrier", rect, 0.6))
            else:
                flag("road_closure", rect)

        # A simulated bag is a brown upright case on the sidewalk.
        brown = cv2.inRange(small, (5, 146, 142), (14, 223, 228))
        for x, y, w, h in regions(brown, 45):
            rect = box(x, y, w, h)
            point = ground(meta, rect)
            if (
                point
                and 0.45 < w / h < 1.25
                and 8 < abs(point[1] - round(point[1] / 96) * 96) < 11
            ):
                extra.append(Track(-3, "suitcase", rect, 0.5))
                break

        self.flames = [(s, x, kind) for s, x, kind in self.flames if now - s < 2]
        hot = cv2.inRange(small, (10, 128, 225), (34, 255, 255))
        merged = cv2.morphologyEx(hot, cv2.MORPH_CLOSE, np.ones((6, 6), np.uint8))
        for x, y, w, h in regions(merged, 90):
            patch = small[y : y + h, x : x + w]
            if h < 20 or w < 9 or w > 1.6 * h or patch[:, :, 2].std() < 48:
                continue
            if not 27 < hot[y : y + h, x : x + w].mean() < 140:
                continue
            # A flame flickers across a mixture of red and yellow pixels.
            if (
                self.last_hot is None
                or np.mean(
                    self.last_hot[y : y + h, x : x + w] != hot[y : y + h, x : x + w]
                )
                < 0.09
            ):
                continue
            if (
                np.mean(patch[:, :, 0] < 10) < 0.115
                or np.mean(patch[:, :, 0] > 18) < 0.14
            ):
                continue
            rect = box(x, y, w, h)
            near = any(
                t.label in VEHICLES
                and t.box[0] - w * sx < rect[0] < t.box[2] + w * sx
                and t.box[1] - h * sy < rect[3] < t.box[3] + h * sy
                for _, t in self.recent_cars
            )
            # Retain the observed source as the smoke obscures a vehicle.
            kind = next(
                (k for _, origin, k in self.flames if abs(origin - x) < w),
                flame_source(ground(meta, rect), near),
            )
            self.flames.append((now, x, kind))
            flag(kind, rect, 0.5)
        self.last_hot = hot
        self.since = {k: v for k, v in self.since.items() if k in seen}
        return extra, events

    def painted_motion(self, meta, small, box, flag):
        """Match visible paint patches when fast motion defeats box overlap tracking."""
        now = meta["seconds"]
        previous = self.motion
        self.motion = []
        positions = []
        for color, (lo, hi) in enumerate(
            [
                ((0, 150, 120), (8, 255, 255)),
                ((87, 65, 80), (105, 200, 220)),
                ((16, 160, 180), (29, 255, 255)),
            ]
        ):
            mask = cv2.inRange(small, lo, hi)
            for x, y, w, h in regions(mask, 100):
                if w < 15 or not 0.55 < w / h < 2 or y + h >= 359:
                    continue
                rect = box(x, y, w, h)
                p = ground(meta, rect)
                if not p or not lane(p):
                    continue
                axis, offset = lane(p)
                if not 1 < abs(offset) < 6.8:
                    continue

                choices = [
                    (dist(p, old[-1][1]), idx)
                    for idx, (c, old) in enumerate(previous)
                    if c == color and abs(old[-1][1][1 - axis] - p[1 - axis]) < 0.85
                ]
                path = []
                if choices:
                    gap, idx = min(choices)
                    old = previous[idx][1]
                    if gap < 32 * (now - old[-1][0]):
                        path = previous.pop(idx)[1]
                path = [(s, q) for s, q in path if now - s < 1.6] + [(now, p)]
                self.motion.append((color, path))
                if len(path) >= 3 and dist(path[-3][1], p) < 0.6:
                    positions.append((rect, p))
                if len(path) >= 2:
                    s, q = path[-2]
                    speed = dist(p, q) / (now - s)
                    if 10 < speed < 26 and any(
                        dist(p, walker) < 6.1 and dist(q, walker) > dist(p, walker) + 1
                        for _, walker in self.walkers
                    ):
                        self.approaches.append((now, p))
                if len(path) < 4:
                    continue
                rates = [
                    (b[axis] - a[axis]) / (t - s)
                    for (s, a), (t, b) in itertools.pairwise(path)
                ]
                if now - path[-4][0] >= 0.25 and all(
                    17 < abs(v) < 31 for v in rates[-3:]
                ):
                    if all(v * offset > 0 for v in rates[-3:]):
                        flag("wrong_way", rect, 0)
                    elif all(v * offset < 0 for v in rates[-3:]):
                        flag("speeding", rect, 0)
                if (
                    len(rates) >= 6
                    and min(map(abs, rates[:3])) > 8
                    and max(map(abs, rates[-2:])) < 3
                ):
                    flag("sudden_braking", rect, 0)
        return positions
