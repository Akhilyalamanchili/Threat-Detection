"""Run rendered evaluation clips. Folder names are read only for reporting."""

import argparse
import os
from pathlib import Path

from .__main__ import replay


def evaluate(models, manifest):
    from .vision import Camera

    camera = Camera()
    detected = set()
    for meta, image in replay([manifest]):
        if meta["seconds"] <= camera.last:
            continue
        _, events = camera.process(meta, models.detect(image), image)
        detected.update(kind for kind, *_ in events)
    return detected


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("folders", type=Path, nargs="+")
    args = parser.parse_args()
    os.environ.setdefault("YOLO_CONFIG_DIR", str(Path(".phase4/config").resolve()))
    from .vision import Models

    models = Models(Path(".tools/models"))
    for folder in args.folders:
        for manifest in sorted(folder.glob("*/frames.jsonl")):
            detections = evaluate(models, manifest)
            print(folder.name, manifest.parent.name, sorted(detections), flush=True)


if __name__ == "__main__":
    main()
