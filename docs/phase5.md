# Phase 5.1 · Cross-camera tracking

Run `./phase4/run.sh` and open [the command centre](http://127.0.0.1:8765). The existing launcher now includes cross-camera matching. Select **Camera links** to see the last 30 associations in this simulation run. Select a row to switch to the destination camera's latest image. A link records a match between views, including overlapping views. It does not establish that an object has left the source view.

Each trackable pedestrian, bicycle, motorcycle or motor vehicle gets a short-lived ID such as `G0001`. IDs restart each simulation run. Use the run ID and global ID together when comparing evidence. The original ByteTrack ID remains camera-local. The dashboard draws the global ID on previews and shows it on alerts tied directly to an object. A fire plume or group-level incident may have no individual ID.

## Matching

The registry compares a new track with recent tracks from neighbouring cameras. It checks object group, estimated street position, elapsed simulation time, predicted motion and a colour histogram from the centre of the bounding box. Car, bus and truck share a matching group because the object detector sometimes switches those labels. The matcher uses a one-to-one assignment. Both sides must have a clear best match, or the observation starts a new global ID.

Appearance features stay in memory and expire after six simulated seconds. A view change or frame gap over one second clears that camera's local bindings. Matches are tentative. Identical clothing or vehicle paint, missed detections, nighttime lighting, crowded scenes and inaccurate ground projections can cause false matches or split tracks. The current implementation does not revisit an ambiguous first match or follow subjects through long blind intervals.

The append-only `.phase4/evidence/handovers.jsonl` records each association with source and destination IDs, tick, time gap and matching cost. Lower costs mean a closer match. The score is not a probability. A small negative gap can occur with different delivery delays.

## Reproduce the controlled check

Render an isolated car and walker from two temporary test camera positions, then replay the resulting images. The simulator exports no subject IDs to the matcher.

```sh
NAGAR_CLIPS="$PWD/.phase4/pair" ./run.sh --script res://tests/handover.gd -- --walker
.venv/bin/python -m phase4 --verbose --centre 8765 --replay .phase4/pair/frames.jsonl
```

The development replay matched both subjects from C01 to C02 after 0.67 simulated seconds. This checks the pipeline under controlled conditions. Accuracy across the default district views has not been measured.

## Phase 5.2 · Browser camera input

With the Phase 4 dependencies and Godot 4.4.1 Web export templates installed, run from the project root:

```sh
mkdir -p .phase4/web
.tools/godot --headless --path simulation --export-release Web
.venv/bin/python -m phase4 --web 8766 --centre 8765 --full
```

Open one [simulation](http://127.0.0.1:8766/) and the [command centre](http://127.0.0.1:8765/) side by side. Keep the simulation visible so the browser continues rendering. Hover over **Browser** in the command centre to see its run ID. **Detection** toggles frame delivery. Abstract mode suspends pixel analysis.

The browser sends sampled 640×360 RGB frames and camera calibration over loopback. The enlarged view renders at the configured camera resolution. Each camera has one pending frame slot on the server. Slow rendering or inference can cause gaps in tracking and missed events.

## Hackathon build

After exporting WebGL and installing the model weights, run `python deploy/package.py` from the repository root. The resulting `.phase4/nagar-demo.zip` includes the prebuilt client, model files, Python service and host configuration. See the [demo guide](../deploy/README.md) for startup and deployment.

The [monitor](http://127.0.0.1:8766/monitor) shares the simulation port. Camera history tolerates a gap of 1.8 simulated seconds for the browser. LangGraph reviews camera observations, risk and simulated response. The built-in fallback creates reports without a language model. Run `.venv/bin/python -m unittest discover -s phase4 -t .` to check the pipeline, including the disputed fire and collision projection cases.
