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
