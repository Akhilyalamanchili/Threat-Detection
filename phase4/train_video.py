"""Train without mixing camera trials between training and validation."""

import argparse
from pathlib import Path

import cv2
import torch
from torch import nn

from .temporal import LABELS, WINDOW, Autoencoder, SlowFast, features, grayscale, motion


def examples(root, trials):
    xs, ys = [], []
    for i in trials:
        for label, name in enumerate(LABELS):
            frames = [
                grayscale(cv2.imread(str(root / str(i) / name / f"{k:03}.png")))
                for k in range(40)
            ]
            for start in range(0, len(frames) - WINDOW + 1, 2):
                xs.append(motion(frames[start : start + WINDOW]))
                ys.append(label)
    return torch.stack(xs), torch.tensor(ys)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("clips", type=Path)
    args = parser.parse_args()
    torch.manual_seed(31)
    torch.set_num_threads(4)
    train, y = examples(args.clips, range(5))
    test, truth = examples(args.clips, [5])
    model = SlowFast()
    optimizer = torch.optim.AdamW(model.parameters(), lr=0.002)
    scheduler = torch.optim.lr_scheduler.CosineAnnealingLR(optimizer, 36)
    for epoch in range(36):
        model.train()
        for ix in torch.randperm(len(train)).split(16):
            x = train[ix]
            if torch.rand(1).item() < 0.5:
                x = x.flip(-1)
            x = x.roll(
                (int(torch.randint(-4, 5, ())), int(torch.randint(-9, 10, ()))),
                dims=(2, 3),
            )
            x = (x * (0.65 + 0.7 * torch.rand(len(ix), 1, 1, 1))).clamp(max=1)
            optimizer.zero_grad()
            loss = nn.functional.cross_entropy(model(x), y[ix])
            loss.backward()
            optimizer.step()
        scheduler.step()
        print(epoch, round(loss.item(), 3), flush=True)
    model.eval()
    auto = Autoencoder()
    normal = features(train[y < 2])
    # Include variations in exposure and framing in the normal-motion baseline.
    normal = torch.cat(
        [normal, normal * 1.5, normal.roll(1, dims=2), normal.roll(-1, dims=2)]
    )
    optimizer = torch.optim.Adam(auto.parameters(), lr=0.008)
    for _ in range(180):
        optimizer.zero_grad()
        loss = (auto(normal) - normal).square().mean()
        loss.backward()
        optimizer.step()
    with torch.no_grad():
        error = (auto(normal) - normal).square().mean((1, 2))
        threshold = max(1e-7, torch.quantile(error, 0.99).item())
        pred = model(test).argmax(1)
        print("Held-out windows correct", int((pred == truth).sum()), len(test))
        print(torch.bincount(truth * len(LABELS) + pred, minlength=25).reshape(5, 5))
        unseen = features(test[truth < 2])
        print(
            "Normal validation windows above threshold",
            int(((auto(unseen) - unseen).square().mean((1, 2)) > threshold).sum()),
            len(unseen),
        )
    torch.save(
        {
            "activity": model.state_dict(),
            "auto": auto.state_dict(),
            "threshold": threshold,
        },
        ".tools/models/nagar-video.pt",
    )


if __name__ == "__main__":
    main()
