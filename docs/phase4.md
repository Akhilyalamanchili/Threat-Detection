# Phase 4 · Nagar command centre

From the repository root on Linux, run `./phase4/setup.sh` once. This uses uv, curl and sha256sum to prepare Python 3.12, CPU PyTorch, YOLO11n and YOLO11n-pose. The project includes the fire and video checkpoints in `phase4/weights`. Setup copies them into `.tools/models` without replacing local fine-tunes.

```sh
./phase4/run.sh
```

Open [the command centre](http://127.0.0.1:8765). Select C02, then trigger **Vehicle fire** at **Central east** in Godot. Press minus twice for 0.25× simulation speed on a CPU. To concentrate processing on a few views, launch with `./phase4/run.sh --cameras C02 C04`. Closing Godot stops the local service.

Use **All cameras** for the wall, select a feed to enlarge it, or open an incident to review its original images. Priority and unreviewed filters apply to the most recent 200 reports. Review state stays in this browser. Reports from previous sessions remain in the evidence folder. Times on reports are simulation seconds. Green dots indicate recent updates. The dashboard is read-only over loopback. Any local client able to access that port can see the previews and evidence.

## Observation flow

One Python process shares inference models across eight independent agents. Each agent has its own ByteTrack trackers and time series. Godot publishes delivered images and camera calibration to one replaceable file per sensor. Only the latest frame survives when the reader falls behind. The agent resets tracking after a gap over one simulated second, PTZ change or profile change. Performance depends on CPU and simulation rate. Missed frames can hide short events.

Agents exchange reports through in-memory neighbour inboxes. The central board groups compatible reports within four seconds and six metres. It estimates positions by projecting box bottoms onto the street plane. This approximation breaks down on the flyover and for elevated smoke. A source can refine a smoke alert into a fire and then a specific fire type. The evidence log retains those updates under one ID. The confidence score averages recent camera votes and adds 0.1 for each additional camera, capped at one. It is a review heuristic. The same model can make the same mistake on multiple cameras.

## Coverage

| Scenario | Camera evidence used for a review candidate |
| --- | --- |
| Vehicle fire, building fire | Flicker, mixed flame colours and recent vehicle overlap. A separate fine-tuned YOLO11n tracks flame and smoke regions. |
| Collision, pileup, pedestrian collision | Close stopped vehicles, successive painted vehicles, pedestrian proximity and abrupt approach followed by a stop. |
| Speeding, sudden braking, wrong way | Estimated ground motion and lane direction. The speed threshold is 17 m/s. |
| Stalled car, illegal parking | Stationary vehicle away from a junction or straddling the curb. The parking scenario was moved to the curb to distinguish it visually. |
| Road closure, flood, signal failure | Striped barriers, large blue road patches or a red lens visible during its expected green phase. |
| Congestion | At least five slow or stopped vehicles clustered within 25 metres for three seconds. Higher simulation demand alone does not guarantee a visible queue. |
| Crowd, panic, erratic walking | Group geometry, outward motion and repeated changes of direction. |
| Restricted entry, unattended bag | Crossing a visible sidewalk barrier or leaving a previously attended stationary bag. |
| Steam, bus queue | Benign controls for fire and crowd tests. |
| Sensor outage, network outage | Independent capture and delivery counters. A two-second delivery gap with continuing capture suggests network loss. Frozen feeds and recovery are reported separately. If the entire simulator stops, previews become stale. |

Pose estimation also checks for a transition from upright to sustained horizontal torso orientation. A generic stopped-vehicle rule runs after 20 seconds. The motion, colour and signal rules assume the default 96 m grid, left-hand traffic, default signal timing and RGB materials. Camera agents cannot verify actual physical impact, intent, legality, or the cause of an apparent emergency. Treat the results as simulator experiments.

## Evidence and replay

Original-view JPEGs, alert history in `alerts.jsonl` and feed changes in `health.jsonl` stay under `.phase4/evidence`. Use `--out` for separate experiments. The latest frames remain under `.phase4/feeds`. There is no automatic deletion. The command centre draws boxes on previews only.

```sh
.venv/bin/python -m phase4 --full --centre 8765 --replay /path/to/frames.jsonl
```

Pass multiple manifests to interleave exports from the same run. Keep their referenced images alongside them. Replay stays open for review until Ctrl+C. Without `--centre` the process exits after the last frame. For separate live terminals use the following two commands.

```sh
.venv/bin/python -m phase4 --full --centre 8765 --live .phase4/feeds
NAGAR_FEEDS="$PWD/.phase4/feeds" ./run.sh
```

Omit `--full` for a lighter object and tracking pipeline with visual rules. Enable pose separately with `--pose` and supply a trusted custom YOLO checkpoint with `--fire PATH`. Each alert includes a text summary. Optional local captions can be added after capture using `.venv/bin/python -m phase4.describe MODEL` with an already installed Ollama vision model on localhost port 11434. Captions are separate text files and never affect detection.

## Training and evaluation

Run `./phase4/train.sh` with a graphical renderer to regenerate training clips and replace local simulation checkpoints. Godot renders matching frames with and without smoke and fire for bounding-box supervision. Five camera trials train the models and a sixth provides validation. The live bridge receives no actor IDs or scenario names. Training directories and evaluation labels stay outside live inference.

- The fine-tuned fire model achieved 0.826 flame and 1.000 smoke mAP@50 on 42 synthetic validation frames from one viewpoint. This small correlated set cannot establish general accuracy.
- A compact SlowFast variant and LSTM autoencoder use 12-frame motion windows. They supply experimental activity estimates and a reconstruction error relative to a normal-motion threshold. Neither independently raises an alert. The revised classifier recognized 23 of 75 overlapping validation windows. Four of 30 routine or queue windows exceeded the anomaly threshold. The validation view informed tuning. These are development measurements.
- Across selected rendered views the visual rules generated each of the 19 target kinds at least once. Congestion required an explicit ten-car test queue. Several views missed occluded incidents, and some produced extra candidates. This is a coverage check, not a precision or recall estimate.

```sh
.venv/bin/python -m unittest discover -s phase4 -t .
NAGAR_FEEDS="$(mktemp -d)" ./run.sh --headless --script res://tests/bridge.gd
./run.sh --headless --script res://tests/cameras.gd
./run.sh --headless --script res://tests/scenarios.gd
```

For graphical evaluation, render into separate directories before running the rule evaluator. The optional controlled queue changes only the evaluation scene.

```sh
NAGAR_CLIPS="$PWD/.phase4/eval/main" ./run.sh --script res://tests/threat_clips.gd
NAGAR_CAMERA=4 NAGAR_CLIPS="$PWD/.phase4/eval/east" ./run.sh --script res://tests/threat_clips.gd -- 'Building fire'
NAGAR_CAMERA=3 NAGAR_SITE=1 NAGAR_WARMUP=10 NAGAR_CLIPS="$PWD/.phase4/eval/west" ./run.sh --script res://tests/threat_clips.gd -- 'Signal failure'
NAGAR_QUEUE=1 NAGAR_VEHICLES=0 NAGAR_CLIPS="$PWD/.phase4/eval/queue" ./run.sh --script res://tests/threat_clips.gd -- 'Congestion'
.venv/bin/python -m phase4.evaluate .phase4/eval/*
```
