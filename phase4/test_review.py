import json
import unittest

import cv2
import numpy as np

from .__main__ import GRAPH
from .agents import Board, Temporal
from .review import workflow
from .scene import flame_source
from .test_agents import frame, obj
from .threats import converging
from .web_feed import decode


class ReviewTests(unittest.TestCase):
    def test_vehicle_fire_peer_projection(self):
        board = Board(GRAPH)
        first = board.report(frame(1, "C02"), "vehicle_fire", obj(), (52.44, -4.67), 0.55)
        peer = board.report(frame(3), "vehicle_fire", obj(), (46.38, -4.42), 0.55)
        other = board.report(frame(3, "C04"), "vehicle_fire", obj(), (65, -5), 0.55)
        self.assertEqual(first["id"], peer["id"])
        self.assertNotEqual(first["id"], other["id"])

    def test_occluded_fire_source(self):
        for point in [(48.66, -5.43), (44.87, -3.89), (51.72, -4.66)]:
            self.assertEqual(flame_source(point, False), "vehicle_fire")
        self.assertEqual(flame_source((53, -13.1), False), "building_fire")
        self.assertEqual(flame_source(None, False), "fire")

    def test_browser_skip(self):
        tracker = Temporal(1.8)
        for t in (0, 0.76, 2.29):
            events = tracker.update(frame(t), [obj()])
        self.assertEqual(events[0][0], "fire")
        self.assertFalse(tracker.update(frame(4.2), [obj()]))

    def test_disputed_fire_has_one_response(self):
        board = Board(GRAPH)
        # Rounded projections from the three-view browser fire demonstration.
        first = board.report(frame(8.27, "C02"), "vehicle_fire", obj(), (47.7, -5.6), 0.55)
        second = board.report(frame(9.83), "building_fire", obj(), (46.4, -4.4), 0.55)
        last = board.report(frame(13.6, "C04"), "building_fire", obj(), (50.9, -4.8), 0.55)
        self.assertEqual(first["id"], second["id"])
        self.assertEqual(first["id"], last["id"])
        self.assertEqual(last["sources"], ["C01", "C02", "C04"])
        self.assertEqual(last["kind"], "fire")
        self.assertTrue(last["conflict"])
        review = workflow().invoke({"report": last})
        self.assertEqual(review["unit"], "Fire engine")
        self.assertIn("disagree", review["description"])

    def test_projection(self):
        self.assertTrue(converging((-10, 0), (10, 0), (0, -10), (0, 10)))
        self.assertFalse(converging((-10, 0), (-10, 0), (0, -10), (0, -10)))
        self.assertFalse(converging((-10, 0), (10, 0), (0, 0), (10, 0)))

    def test_frame_formats(self):
        image = np.full((360, 640, 3), [17, 80, 206], dtype=np.uint8)
        meta = dict(frame(1), run_id="1-2-3", sequence=1)
        for encoding, data in [("jpeg", cv2.imencode(".jpg", image)[1].tobytes()),
                               ("rgb", image[:, :, ::-1].tobytes())]:
            header = json.dumps(dict(meta, encoding=encoding)).encode() + b"\n"
            _, restored = decode(header + data)
            np.testing.assert_allclose(restored, image, atol=3)
            with self.assertRaises((ValueError, OSError)):
                decode(header + b"bad")
