"""Feed diagnostics are separate from visual incident fusion."""


class Health:
    def __init__(self):
        self.run = None
        self.state = {}

    def check(self, packet):
        if self.run != packet["run_id"] or packet["abstract"]:
            self.run = packet["run_id"]
            self.state.clear()
        if packet["abstract"]:
            return
        now = packet["seconds"]
        for cam, (capture, delivery, frozen) in packet["counts"].items():
            old, sent, sampled_at, sent_at, previous = self.state.get(
                cam, (capture, delivery, now, now, None)
            )
            if capture != old:
                sampled_at = now
            if delivery != sent:
                sent_at = now
            fault = None
            if now - sent_at >= 2:
                if frozen:
                    fault = "frozen_feed"
                elif now - sampled_at >= 1.5:
                    fault = "sensor_outage"
                else:
                    fault = "network_outage"
            self.state[cam] = capture, delivery, sampled_at, sent_at, fault
            if previous != fault:
                yield {
                    "camera": cam,
                    "run_id": self.run,
                    "seconds": now,
                    "tick": packet["tick"],
                    "kind": fault or "feed_restored",
                    "capture": capture,
                    "delivery": delivery,
                }
