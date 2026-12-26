import unittest
from unittest.mock import patch

import numpy as np

from .agents import Track
from .health import Health
from .scene import Scene, project
from .test_agents import frame
from .threats import Threats


class FeedTests(unittest.TestCase):
    def test_lost_and_recovered(self):
        health = Health()
        for tick in range(4):
            counts = {
                "C01": [0, 0, False],
                "C02": [tick, 0, False],
                "C03": [tick, tick, False],
                "C04": [0, 0, True],
            }
            if tick == 3:
                counts = {cam: [3, 3, False] for cam in counts}
            events = list(
                health.check(
                    {
                        "seconds": tick,
                        "tick": tick,
                        "run_id": "run",
                        "abstract": False,
                        "counts": counts,
                    }
                )
            )
            expected = {
                2: ["sensor_outage", "network_outage", "frozen_feed"],
                3: ["feed_restored"] * 3,
            }
            self.assertEqual([e["kind"] for e in events], expected.get(tick, []))

    def test_abstract_and_reset(self):
        health = Health()
        for t, run, abstract in [
            (0, "a", False),
            (4, "b", False),
            (9, "b", True),
            (10, "b", False),
        ]:
            self.assertEqual(
                list(
                    health.check(
                        {
                            "seconds": t,
                            "tick": t,
                            "run_id": run,
                            "counts": {"C02": [0, 0, False]},
                            "abstract": abstract,
                        }
                    )
                ),
                [],
            )


class StreetTests(unittest.TestCase):
    def observe(self, objects, steps=25):
        rules = Threats()
        seen = set()
        with patch("phase4.threats.ground", side_effect=lambda meta, box: box[:2]):
            for i in range(steps):
                t = i / 4
                tracks = [
                    Track(j, label, [x, z, 0, 0], 0.75)
                    for j, (label, x, z) in enumerate(objects(t))
                ]
                seen.update(e[0] for e in rules.update(frame(t), tracks))
        return seen

    def test_speed_and_direction(self):
        for dx, kind in [(21, "speeding"), (-21, "wrong_way")]:
            self.assertIn(
                kind, self.observe(lambda t, dx=dx: [("car", 48 + dx * t, -5)], 5)
            )
        self.assertFalse(self.observe(lambda t: [("car", 25 + 9 * t, -5)], 12))

    def test_traffic(self):
        self.assertIn(
            "congestion",
            self.observe(lambda t: [("car", 28 + 7 * i, -5) for i in range(5)]),
        )
        self.assertIn(
            "collision", self.observe(lambda t: [("car", 40, -5), ("car", 44, -5)])
        )
        self.assertIn(
            "pileup",
            self.observe(lambda t: [("car", 40 + 4 * i, -5) for i in range(3)]),
        )
        self.assertIn(
            "pedestrian_collision",
            self.observe(lambda t: [("car", 40, -5), ("person", 42, -5)]),
        )
        self.assertIn("illegal_parking", self.observe(lambda t: [("car", 40, -7.8)]))
        self.assertIn("stalled_car", self.observe(lambda t: [("car", 40, -5)]))
        self.assertIn(
            "sudden_braking", self.observe(lambda t: [("car", 25 + 12 * min(t, 1), -2)])
        )

    def test_bag_and_crossing(self):
        self.assertFalse(self.observe(lambda t: [("handbag", 40, -9)]))
        self.assertIn(
            "unattended_bag",
            self.observe(lambda t: [("handbag", 40, -9), ("person", 40 + 2 * t, -9)]),
        )
        self.assertIn(
            "restricted_entry",
            self.observe(lambda t: [("barrier", 40, -9), ("person", 38 + t, -9)]),
        )

    def test_queue_and_crowd(self):
        self.assertFalse(
            self.observe(lambda t: [("person", 40 + i, -9) for i in range(6)])
        )
        self.assertIn(
            "crowd",
            self.observe(
                lambda t: [
                    ("person", 40 + i % 3 * 2, -9 + i // 3 * 2) for i in range(6)
                ]
            ),
        )
        self.assertIn(
            "panic",
            self.observe(
                lambda t: [
                    ("person", 40 + x * (1 + 3 * t), -9 + y)
                    for x in (-1, 1)
                    for y in (-1, 1)
                ],
                5,
            ),
        )
        self.assertIn(
            "erratic_walking",
            self.observe(lambda t: [("person", 40 + 5 * np.sin(t * 1.1), -9)]),
        )

    def test_pixels(self):
        for kind, color in [
            ("flood", (175, 143, 75)),
            ("road_closure", (32, 80, 248)),
            (None, (235, 235, 235)),
        ]:
            scene = Scene()
            image = np.zeros((360, 640, 3), np.uint8)
            image[180:230, 210:450] = color
            if kind == "road_closure":
                image[200:208, 210:450] = 255
            for t in (0, 0.2, 0.5):
                meta = dict(frame(t), width=640, height=360, location_m=[40, 10, 63])
                _, events = scene.inspect(meta, image, [])
            self.assertEqual([e[0] for e in events], [kind] if kind else [])

    def test_signal(self):
        scene = Scene()
        image = np.zeros((360, 640, 3), np.uint8)
        for t in (2, 2.5, 3):
            meta = dict(frame(t), width=640, height=360, location_m=[-3.2, 8, 34])
            # South-facing signal is normally red during the east-west green.
            self.assertFalse(scene.inspect(meta, image, [])[1])
        for t in (28, 28.5, 29):
            meta = dict(meta, seconds=t)
            u, v, _ = project(meta, [[-3.2, 5.05, 12.29]])[0]
            image[int(v) - 3 : int(v) + 3, int(u) - 3 : int(u) + 3] = (40, 55, 255)
            _, events = scene.inspect(meta, image, [])
        self.assertEqual(events[0][0], "signal_failure")
