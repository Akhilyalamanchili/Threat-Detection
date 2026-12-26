import json
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

import numpy as np

from .__main__ import GRAPH, replay, save_report
from .agents import Board, Temporal, Track, ground


def frame(seconds, cam="C01"):
    return {
        "camera": cam,
        "run_id": "sim",
        "tick": int(seconds * 30),
        "seconds": seconds,
        "width": 100,
        "height": 100,
        "hfov_deg": 90,
        "location_m": [0, 10, 0],
        "rotation_xyzw": [0, 0, 0, 1],
        "profile": "RGB",
    }


def obj(label="fire", ident=1):
    return Track(ident, label, [40, 60, 60, 100], 0.8)


class Tests(unittest.TestCase):
    def test_ground(self):
        np.testing.assert_allclose(ground(frame(0), obj().box), [0, -10])
        self.assertIsNone(ground(frame(0), [20, 10, 40, 40]))

    def test_misses_reset(self):
        agent = Temporal()
        for t in [0, 0.2, 2, 2.2]:
            self.assertFalse(agent.update(frame(t), [obj()]))
        self.assertTrue(agent.update(frame(2.5), [obj()]))
        agent.update(frame(2.6), [])
        self.assertFalse(agent.update(frame(2.7), [obj()]))

    def test_fall_transition(self):
        agent = Temporal()
        for t in range(3):
            self.assertFalse(agent.update(frame(t), [obj("prone")]))
        agent.update(frame(3), [obj("upright")])
        for t in [3.1, 3.6, 4.2]:
            events = agent.update(frame(t), [obj("prone")])
        self.assertEqual(events[0][0], "possible_fall")

    def test_stopped_vehicle(self):
        agent = Temporal()
        for t in range(20):
            self.assertFalse(agent.update(frame(t), [obj("bus")]))
        self.assertEqual(agent.update(frame(20), [obj("bus")])[0][0], "stopped_vehicle")
        moving = obj("bus")
        moving.box = [60, 60, 80, 100]
        self.assertFalse(agent.update(frame(21), [moving]))

    def test_fusion(self):
        board = Board(GRAPH)
        event = ("fire", obj(), (0, 0), 0.8)
        a = board.report(frame(0), *event)
        self.assertIn(a["id"], board.inboxes["C02"])
        self.assertIsNone(board.report(frame(1), *event))
        b = board.report(frame(2, "C02"), *event)
        self.assertEqual(b["id"], a["id"])
        self.assertEqual(b["status"], "corroborated")
        self.assertGreater(b["confidence"], a["confidence"])
        board.expire(7)
        self.assertFalse(board.inboxes["C02"])

    def test_no_false_merge(self):
        for cam, t, point in [
            ("C08", 1, (0, 0)),
            ("C02", 1, (30, 0)),
            ("C02", 5, (0, 0)),
            ("C02", 1, None),
        ]:
            board = Board(GRAPH)
            board.report(frame(0), "fire", obj(), (0, 0), 0.8)
            b = board.report(frame(t, cam), "fire", obj(), point, 0.8)
            self.assertEqual(b["status"], "candidate")

    def test_evidence_and_replay(self):
        with TemporaryDirectory() as d:
            path = Path(d)
            img = np.zeros((100, 100, 3), dtype=np.uint8)
            report = Board(GRAPH).report(frame(0), "fire", obj(), (0, 0), 0.8)
            save_report(path, report, img)
            entry = json.loads((path / "alerts.jsonl").read_text())
            manifest = path / "frames.jsonl"
            manifest.write_text(
                "\n".join(
                    json.dumps(dict(frame(t), file=entry["evidence"])) for t in (2, 1)
                )
            )
            frames = list(replay([manifest]))
            self.assertEqual(frames[0][0]["seconds"], 1)
            self.assertEqual(frames[0][1].shape, img.shape)
