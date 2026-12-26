"""Small two-rate video classifier and a normal-motion LSTM autoencoder."""

from collections import deque

import cv2
import numpy as np
import torch
from torch import nn

LABELS = ("Routine", "Bus queue", "Crowd", "Panic", "Erratic walking")
WINDOW = 12


def grayscale(image):
    return cv2.cvtColor(
        cv2.resize(image, (96, 64), interpolation=cv2.INTER_AREA), cv2.COLOR_BGR2GRAY
    )


def motion(frames):
    # Suppress the fixed background. Both pathways see the same 2-second interval.
    x = torch.as_tensor(np.stack(frames), dtype=torch.float32) / 255
    return torch.diff(x, dim=0, prepend=x[:1]).abs().clamp(max=0.5) * 2


def features(batch):
    return nn.functional.avg_pool2d(batch, (16, 24)).flatten(2)


def conv(a, b, stride):
    return nn.Sequential(
        nn.Conv3d(a, b, 3, padding=1, stride=stride, bias=False),
        nn.BatchNorm3d(b),
        nn.SiLU(),
    )


class SlowFast(nn.Module):
    """Compact SlowFast variant with lateral temporal downsampling."""

    def __init__(self):
        super().__init__()
        self.fast = nn.Sequential(conv(1, 4, (1, 2, 2)), conv(4, 8, (1, 2, 2)))
        self.slow = nn.Sequential(conv(1, 12, (1, 2, 2)), conv(12, 16, (1, 2, 2)))
        self.lateral = nn.Conv3d(8, 8, (3, 1, 1), stride=(3, 1, 1))
        self.fused = nn.Sequential(conv(24, 24, (1, 2, 2)), nn.AdaptiveAvgPool3d(1))
        self.head = nn.Sequential(nn.Dropout(0.2), nn.Linear(32, len(LABELS)))

    def forward(self, x):
        x = x.unsqueeze(1)
        fast = self.fast(x)
        slow = self.slow(x[:, :, ::3])
        fused = self.fused(torch.cat([slow, self.lateral(fast)], dim=1)).flatten(1)
        return self.head(torch.cat([fused, fast.mean((2, 3, 4))], dim=1))


class Autoencoder(nn.Module):
    def __init__(self):
        super().__init__()
        self.encoder = nn.LSTM(16, 8, batch_first=True)
        self.decoder = nn.LSTM(8, 16, batch_first=True)
        self.output = nn.Linear(16, 16)

    def forward(self, x):
        _, (hidden, _) = self.encoder(x)
        decoded, _ = self.decoder(hidden[-1].unsqueeze(1).expand(-1, x.size(1), -1))
        return self.output(decoded)


class Video:
    def __init__(self, checkpoint):
        state = torch.load(checkpoint, map_location="cpu", weights_only=True)
        self.activity = SlowFast().eval()
        self.activity.load_state_dict(state["activity"])
        self.auto = Autoencoder().eval()
        self.auto.load_state_dict(state["auto"])
        self.threshold = state["threshold"]
        self.windows = {}

    @torch.inference_mode()
    def update(self, meta, image):
        cam = meta["camera"]
        view = (
            meta["run_id"],
            meta["rotation_xyzw"],
            meta["hfov_deg"],
            meta["profile"],
        )
        now = meta["seconds"]
        previous, window = self.windows.get(cam, (None, deque(maxlen=WINDOW)))
        if view != previous or (window and now - window[-1][0] > 0.65):
            window.clear()
        self.windows[cam] = (view, window)
        if not window or now - window[-1][0] >= 0.12:
            window.append((now, grayscale(image)))
        if len(window) < WINDOW:
            return {}
        x = motion([im for _, im in window]).unsqueeze(0)
        scores = self.activity(x).softmax(1)[0]
        f = features(x)
        error = (self.auto(f) - f).square().mean().item()
        return {
            "activity": LABELS[int(scores.argmax())],
            "activity_score": round(scores.max().item(), 3),
            "anomaly_ratio": round(error / self.threshold, 2),
        }
