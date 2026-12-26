from unittest import TestCase
from unittest.mock import patch

import numpy as np

from .__main__ import GRAPH
from .agents import Track
from .reid import Registry
from .test_agents import frame


class AssociationTests(TestCase):
    def setUp(self):
        self.registry = Registry(GRAPH)
        self.image = np.zeros((100, 100, 3), np.uint8)
        self.image[:, :50] = (0, 0, 240)
        self.image[:, 50:] = (240, 0, 0)
        self.projection = patch("phase4.reid.ground", return_value=(10, 12))
        self.ground = self.projection.start()
        self.addCleanup(self.projection.stop)

    def observe(self, cam, t, labels=("person",), run="run", zoom=90):
        tracks = [
            Track(i + 1, label, [x, 10, x + 20, 60], 0.9)
            for i, (label, x) in enumerate(zip(labels, (10, 60)))
        ]
        meta = dict(frame(t, cam), run_id=run, hfov_deg=zoom)
        links = self.registry.update(meta, self.image, tracks)
        return [track.global_id for track in tracks], links

    def test_match_reversed_order_and_stable_overlap(self):
        a, _ = self.observe("C01", 0, ("car", "car"))
        self.image = self.image[:, ::-1].copy()
        b, links = self.observe("C02", 0.3, ("truck", "bus"))
        self.assertEqual(b, a[::-1])
        self.assertEqual(len(set(b)), 2)
        self.assertEqual(len(links), 2)
        self.assertEqual(self.observe("C02", 0.5, ("car", "truck")), (b, []))

    def test_walker_and_car_stay_separate(self):
        a, _ = self.observe("C01", 0, ("person", "car"))
        b, links = self.observe("C02", 0.2, ("person", "car"))
        self.assertEqual(a, b)
        self.assertEqual(len(links), 2)
        self.assertNotEqual(a[0], a[1])

    def test_uncertain_or_competing_matches(self):
        self.image[:] = (0, 0, 240)
        a, _ = self.observe("C01", 0, ("person", "person"))
        b, links = self.observe("C02", 0.2)
        self.assertNotIn(b[0], a)
        self.assertFalse(links)
        _, links = self.observe("C03", 0.3, ("person", "person"))
        self.assertFalse(links)

    def test_colour_graph_time_and_distance(self):
        a, _ = self.observe("C01", 0)
        self.assertFalse(self.observe("C08", 0.1)[1])
        self.image[:] = (240, 0, 0)
        self.assertFalse(self.observe("C02", 0.2)[1])
        self.image[:] = (0, 0, 240)
        self.ground.return_value = (100, 100)
        self.assertFalse(self.observe("C03", 0.3)[1])
        self.ground.return_value = (10, 12)
        self.assertFalse(self.observe("C05", 7)[1])
        self.assertNotIn(a[0], self.registry.identities)

    def test_camera_and_run_reset(self):
        a, _ = self.observe("C01", 0)
        b, _ = self.observe("C01", 0.2, zoom=40)
        self.assertNotEqual(a, b)
        self.assertFalse(self.observe("C02", 0.3, run="next")[1])
        self.assertEqual(
            self.observe("C03", 0.4, ("smoke", "prone"), run="next"), ([None, None], [])
        )
