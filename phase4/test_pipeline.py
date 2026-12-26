"""Run after setup. Repeat a still under two camera IDs to check wiring only."""

import json
import subprocess
import sys
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory


class PipelineTest(unittest.TestCase):
    def test_two_feeds(self):
        with TemporaryDirectory() as folder:
            root = Path(folder)
            manifest = root / "frames.jsonl"
            with manifest.open("w") as out:
                for tick in range(0, 631, 30):
                    for camera in ("C01", "C02"):
                        row = {
                            "camera": camera,
                            "seconds": tick / 30,
                            "tick": tick,
                            "run_id": "test",
                            "profile": "RGB",
                            "width": 1920,
                            "height": 1080,
                            "location_m": [0, 10, 0],
                            "rotation_xyzw": [-0.2, 0, 0, 0.98],
                            "hfov_deg": 87,
                            "file": str(Path("docs/camera-frame.png").resolve()),
                        }
                        print(json.dumps(row), file=out)
            subprocess.run(
                [
                    sys.executable,
                    "-m",
                    "phase4",
                    "--replay",
                    str(manifest),
                    "--out",
                    folder,
                    "--pose",
                ],
                check=True,
            )
            events = [
                json.loads(line)
                for line in (root / "alerts.jsonl").read_text().splitlines()
            ]
            self.assertTrue(any(e["status"] == "corroborated" for e in events))
            self.assertEqual(len(events), len({(e["id"], e["camera"]) for e in events}))
            for event in events:
                self.assertEqual(event["kind"], "stopped_vehicle")
                self.assertEqual(event["seconds"], 20)
                self.assertTrue((root / event["evidence"]).is_file())
