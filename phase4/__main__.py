import argparse
import json
import os
import time
from pathlib import Path

import cv2
import numpy as np

from .agents import Board
from .health import Health
from .reid import Registry

# Street neighbours, including the two PTZ cameras at the centre and north.
EDGES = [(1, 2), (1, 3), (1, 5), (2, 4), (2, 7), (3, 6), (3, 8), (5, 6), (7, 8)]
GRAPH = {f"C{i:02}": [] for i in range(1, 9)}
for a, b in EDGES:
    GRAPH[f"C{a:02}"].append(f"C{b:02}")
    GRAPH[f"C{b:02}"].append(f"C{a:02}")


def replay(paths):
    rows = []
    for path in paths:
        for line in path.read_text().splitlines():
            meta = json.loads(line)
            rows.append((meta, path.parent / meta["file"]))
    for meta, path in sorted(
        rows, key=lambda item: (item[0]["run_id"], item[0]["tick"])
    ):
        yield meta, cv2.imread(str(path))


def live(folder, out, centre=None):
    # Ignore leftovers from sessions which ended before this listener started.
    since = time.time_ns()
    health = Health()
    heartbeat = folder / "health.json"
    seen = {}
    while True:
        if heartbeat.exists() and heartbeat.stat().st_mtime_ns > seen.get(
            heartbeat, since
        ):
            with heartbeat.open() as f:
                seen[heartbeat] = os.fstat(f.fileno()).st_mtime_ns
                for fault in health.check(json.load(f)):
                    if centre:
                        centre.fault(fault)
                    with (out / "health.jsonl").open("a") as log:
                        print(json.dumps(fault), file=log)
                    print("[FEED]", fault["camera"], fault["kind"], flush=True)
        batch = []
        for path in folder.glob("C??.frame"):
            stamp = path.stat().st_mtime_ns
            if stamp < since or seen.get(path) == stamp:
                continue
            with path.open("rb") as f:
                seen[path] = os.fstat(f.fileno()).st_mtime_ns
                meta = json.loads(f.readline())
                batch.append((meta, f.read()))
        for meta, data in sorted(batch, key=lambda item: item[0]["seconds"]):
            yield meta, cv2.imdecode(np.frombuffer(data, np.uint8), cv2.IMREAD_COLOR)
        if not batch:
            time.sleep(0.025)


def save_report(folder, event, image):
    suffix = f"-{event['tick']}-{event['kind']}" if event.get("update") else ""
    name = f"{event['id']}-{event['camera']}{suffix}.jpg"
    if not cv2.imwrite(str(folder / name), image):
        raise OSError(f"Unable to save {name}")
    event["evidence"] = name
    line = json.dumps(event)
    with (folder / "alerts.jsonl").open("a") as log:
        log.write(line + "\n")
    print(
        f"[{event['priority'].upper()}] {event['kind']} · {event['status']} "
        f"· {', '.join(event['sources'])} · {event['seconds']:.1f}s "
        f"· score {event['confidence']:.2f} · {folder / name}",
        flush=True,
    )


def main():
    parser = argparse.ArgumentParser(description="Nagar camera agents")
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--live", type=Path)
    source.add_argument("--web", type=int, metavar="PORT", help="Serve the WebGL simulation and receive CCTV frames")
    source.add_argument("--replay", type=Path, nargs="+", metavar="frames.jsonl")
    parser.add_argument("--models", type=Path, default=Path(".tools/models"))
    parser.add_argument(
        "--centre", type=int, metavar="PORT", help="Serve the local operator dashboard"
    )
    parser.add_argument(
        "--full", action="store_true", help="Enable pose, trained fire and video models"
    )
    parser.add_argument("--cameras", nargs="+", choices=GRAPH)
    parser.add_argument("--pose", action="store_true")
    parser.add_argument("--fire", type=Path)
    parser.add_argument("--out", type=Path, default=Path(".phase4/evidence"))
    parser.add_argument("--verbose", action="store_true")
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    os.environ.setdefault("YOLO_CONFIG_DIR", str(Path(".phase4/config").resolve()))
    if args.web:
        os.environ.setdefault("OMP_WAIT_POLICY", "PASSIVE")
    from .centre import Centre
    from .review import Summaries, workflow
    review = workflow()
    summaries = Summaries(args.out)
    from .temporal import Video
    from .vision import Camera, Models

    video = None
    engines = ["YOLO11n", "ByteTrack", "Cross-camera IDs"]
    registry = Registry(GRAPH)
    if args.full:
        args.pose = True
        args.fire = args.fire or args.models / "nagar-fire.pt"
        video_file = args.models / "nagar-video.pt"
        if not video_file.exists() or not args.fire.exists():
            parser.error(
                "Run phase4/train.sh to create the simulation checkpoints first"
            )
        video = Video(video_file)
        engines += ["SlowFast", "LSTM"]
    if args.pose:
        engines.append("Pose")
    if args.fire:
        engines.append("Fire and smoke")
    models = Models(args.models, args.pose, args.fire)
    if args.web:
        import torch

        # Ultralytics resets the CPU pool when each predictor first selects its device.
        # Warm them before capping inference threads so the browser has CPU time.
        list(models.detect(np.zeros((360, 640, 3), dtype=np.uint8)))
        torch.set_num_threads(2)
        cv2.setNumThreads(1)
    centre = Centre(args.out, args.centre) if args.centre is not None else None
    if centre:
        centre.web_port = args.web
        centre.mode = "Browser" if args.web else "Live" if args.live else "Replay"
        centre.models = engines
    if args.web:
        from .web_feed import browser_frames
        frames = browser_frames(args.web, centre)
    else:
        frames = live(args.live, args.out, centre) if args.live else replay(args.replay)
    run = None
    retired = set()
    print("Camera agents ready", flush=True)
    for meta, image in frames:
        if args.cameras and meta["camera"] not in args.cameras:
            continue
        if image is None or image.shape[:2] != (meta["height"], meta["width"]):
            raise ValueError(f"Bad frame at {meta['camera']} tick {meta['tick']}")
        if meta["run_id"] in retired:
            continue
        if run != meta["run_id"]:
            retired.add(run)
            run = meta["run_id"]
            board = Board(GRAPH)
            # One skipped cycle of eight browser feeds takes about 1.52 seconds.
            cameras = {key: Camera(max_gap=1.8 if args.web else 1.0) for key in GRAPH}
        agent = cameras[meta["camera"]]
        if meta["seconds"] <= agent.last:
            continue
        board.expire(meta["seconds"])
        tracks, events = agent.process(meta, models.detect(image), image)
        links = registry.update(meta, image, tracks)
        if links:
            with (args.out / "handovers.jsonl").open("a") as log:
                for link in links:
                    print(json.dumps(link), file=log)
                    print(
                        "[LINK]",
                        link["global_id"],
                        link["source"],
                        "→",
                        link["camera"],
                        flush=True,
                    )
        insights = video.update(meta, image) if video else {}
        if centre:
            centre.observe(meta, image, tracks, insights, links, list(board.receive(meta)))
        if args.verbose:
            print(
                meta["camera"],
                meta["tick"],
                [f"{t.label}#{t.id} {t.global_id or ''}" for t in tracks],
                flush=True,
            )
        for event in events:
            report = board.report(meta, *event)
            if report:
                report["analysis"] = insights
                result = review.invoke({"report": report})
                report.update(description=result["description"], priority=result["urgency"], unit=result["unit"])
                save_report(args.out, report, image)
                summaries.submit(report)
                if centre:
                    centre.alert(report)
    if centre:
        centre.mode = "Replay complete"
        while True:
            time.sleep(60)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass
