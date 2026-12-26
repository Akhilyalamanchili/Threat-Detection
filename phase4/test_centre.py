import json
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

import numpy as np

from .__main__ import GRAPH, save_report
from .agents import Board
from .centre import Centre
from .temporal import Video
from .test_agents import frame, obj


class CentreTests(unittest.TestCase):
    def test_peer_signals_and_reset(self):
        with TemporaryDirectory() as d, patch("phase4.centre.ThreadingHTTPServer"), patch("phase4.centre.Thread"):
            centre = Centre(Path(d), 8765)
            board = Board(GRAPH)
            image = np.zeros((100, 100, 3), np.uint8)
            meta = frame(1)
            centre.observe(meta, image, [], {})
            event = ("vehicle_fire", obj(), (48, -5), 0.8)
            first = board.report(meta, *event)
            centre.alert(first)
            self.assertEqual(centre.messages[0]["action"], "check")
            self.assertFalse(list(board.receive(frame(0, "C02"))))
            self.assertFalse(list(board.receive(frame(2, "C08"))))
            peer = frame(2, "C02")
            centre.observe(peer, image, [], {}, messages=list(board.receive(peer)))
            self.assertFalse(list(board.receive(peer)))
            self.assertEqual(centre.messages[0]["action"], "received")
            self.assertEqual(centre.signals(peer)[0]["status"], "candidate")
            centre.alert(board.report(peer, *event))
            self.assertEqual(centre.messages[0]["action"], "matched")
            self.assertEqual(centre.signals(peer)[0]["sources"], ["C01", "C02"])
            self.assertFalse(centre.signals(frame(15)))
            reset = dict(frame(0), run_id="next", faults={"C04":"Link down"})
            centre.observe(reset, image, [], {})
            self.assertFalse(centre.messages)
            self.assertFalse(centre.signals(reset))
            self.assertEqual(centre.faults["C04"]["kind"], "Link down")
            centre.observe(dict(reset, faults={}), image, [], {})
            self.assertFalse(centre.faults)

    def test_evidence_and_upgrades(self):
        with (
            TemporaryDirectory() as d,
            patch("phase4.centre.ThreadingHTTPServer"),
            patch("phase4.centre.Thread"),
        ):
            path = Path(d)
            centre = Centre(path, 8765)
            board = Board(GRAPH)
            image = np.zeros((100, 100, 3), np.uint8)
            ids = set()
            for i, kind in enumerate(["smoke", "fire", "vehicle_fire"]):
                meta = frame(i)
                event = board.report(meta, kind, obj(kind, i), (10 * i, 0), 0.8)
                ids.add(event["id"])
                save_report(path, event, image)
                centre.alert(event)
                self.assertTrue(centre.resource("/evidence/" + event["evidence"])[1])
            self.assertEqual(len(ids), 1)
            self.assertEqual(len(list(path.glob("*.jpg"))), 3)
            centre.observe(meta, image, [obj()], {})
            self.assertEqual(
                json.loads(centre.resource("/state")[1])["cameras"]["C01"]["count"], 1
            )
            self.assertIsNone(centre.resource("/evidence/../alerts.jsonl")[1])
            self.assertTrue(centre.resource("/frame/C01")[1])
            self.assertIsNone(board.report(frame(3), "smoke", obj(), (0, 0), 0.8))

    def test_video_reset(self):
        model = Video(Path("phase4/weights/nagar-video.pt"))
        img = np.zeros((100, 100, 3), np.uint8)
        for i in range(12):
            values = model.update(frame(i / 6), img)
        self.assertIn("anomaly_ratio", values)
        self.assertFalse(model.update(frame(2, "C02"), img))
        self.assertFalse(model.update(frame(4), img))
