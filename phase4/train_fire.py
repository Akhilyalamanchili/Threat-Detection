"""Derive bounding boxes by differencing matched Godot renders and fine-tune YOLO."""

import argparse
import os
import shutil
from pathlib import Path

import cv2
import numpy as np


def bounds(foreground, background, threshold):
    mask = np.max(cv2.absdiff(foreground, background), axis=2) > threshold
    y, x = np.nonzero(mask)
    if len(x) < 35:
        return None
    left, right = np.percentile(x, [1, 99])
    top, bottom = np.percentile(y, [1, 99])
    h, w = mask.shape
    return [
        (left + right) / (2 * w),
        (top + bottom) / (2 * h),
        (right - left) / w,
        (bottom - top) / h,
    ]


def prepare(src, target):
    for trial in range(6):
        split = "val" if trial == 5 else "train"
        images = target / "images" / split
        labels = target / "labels" / split
        images.mkdir(parents=True, exist_ok=True)
        labels.mkdir(parents=True, exist_ok=True)
        for kind in ("Vehicle fire", "Building fire", "Steam"):
            for i in range(14):
                path = src / str(trial) / kind / f"{i:03}"
                image = cv2.imread(str(path) + ".png")
                if image is None:
                    raise FileNotFoundError(path)
                rows = []
                if kind != "Steam":
                    smoke = cv2.imread(str(path) + "-smoke.png")
                    clear = cv2.imread(str(path) + "-clear.png")
                    for cls, rect in enumerate(
                        [bounds(image, smoke, 36), bounds(smoke, clear, 24)]
                    ):
                        if rect:
                            rows.append(f"{cls} " + " ".join(f"{v:.5f}" for v in rect))
                name = f"{trial}-{kind.replace(' ', '_')}-{i}"
                cv2.imwrite(str(images / f"{name}.jpg"), image)
                (labels / f"{name}.txt").write_text("\n".join(rows))
    config = target / "data.yaml"
    config.write_text(
        f"path: {target.resolve()}\ntrain: images/train\nval: images/val\nnames: [fire, smoke]\n"
    )
    return config


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("clips", type=Path)
    parser.add_argument("--epochs", type=int, default=16)
    args = parser.parse_args()
    os.environ.setdefault("YOLO_CONFIG_DIR", str(Path(".phase4/config").resolve()))
    os.environ.setdefault("YOLO_OFFLINE", "true")
    from ultralytics import YOLO

    config = prepare(args.clips, Path(".phase4/fire_data"))
    model = YOLO(".tools/models/yolo11n.pt")
    model.train(
        data=str(config.resolve()),
        epochs=args.epochs,
        batch=8,
        imgsz=320,
        workers=0,
        project=str(Path(".phase4/training").resolve()),
        name="fire",
        device="cpu",
        freeze=10,
        plots=False,
        amp=False,
        cache="ram",
        mosaic=0.25,
        close_mosaic=3,
        optimizer="AdamW",
        lr0=0.002,
        seed=13,
    )
    shutil.copyfile(model.trainer.best, ".tools/models/nagar-fire.pt")


if __name__ == "__main__":
    main()
