# Nagar · Threat Detection

[Open the live simulation](https://akhilyalamanchili.github.io/Threat-Detection/) and select **Camera AI** to see all eight simulated feeds with browser-based object, fire and smoke detection. The site loads its models automatically. **Detection** pauses or resumes analysis. For tracking, collaborative incident review and evidence capture, use the Python service below.

Phase 1 provides the Godot city. Phase 2 adds synthetic incidents, response, weather, replay and evaluator logs for cooperative camera experiments. Phase 3 adds eight simulated CCTV feeds. The synthetic district uses left-hand traffic and procedural models inspired by Indian streets. No camera feeds or trained models are required.

[Phase 4 camera agents](docs/phase4.md) add optional Python detection, tracking, incident review and evidence capture. Run `./phase4/setup.sh` once, then `./phase4/run.sh` and open [the local command centre](http://127.0.0.1:8765).

[Phase 5.1 cross-camera tracking](docs/phase5.md) adds shared track IDs and camera handovers to the same command centre.

![Central junction in the running simulation](docs/central.png)

## Install and run

### Windows, macOS or Linux

1. [Download the project ZIP](https://github.com/Akhilyalamanchili/Threat-Detection/archive/refs/heads/main.zip) and extract it. If you already cloned this repository, use your local copy.
2. [Download Godot 4.4.1 Standard](https://godotengine.org/download/archive/4.4.1-stable/) for your operating system. Extract the download and open Godot. The project uses GDScript, so you can skip the .NET edition.
3. In Godot’s Project Manager, click **Import** and select `simulation/project.godot` inside the extracted project. For the ZIP download, the full path ends in `Threat-Detection-main/simulation/project.godot`.
4. Confirm the import, open the project and wait for the editor to finish loading. Press **F5** (**Run Project**).

You should see moving traffic at the central junction. Press **5** to follow a vehicle or **C** to open the eight CCTV feeds.

### Linux x86-64 terminal setup

If you prefer the terminal, run these commands with Git, curl and unzip installed. They download Godot into the project’s local `.tools/` folder.

```sh
git clone https://github.com/Akhilyalamanchili/Threat-Detection.git
cd Threat-Detection
mkdir -p .tools
curl -fL https://github.com/godotengine/godot/releases/download/4.4.1-stable/Godot_v4.4.1-stable_linux.x86_64.zip -o .tools/godot.zip
unzip -o .tools/godot.zip -d .tools
mv .tools/Godot_v4.4.1-stable_linux.x86_64 .tools/godot
chmod +x .tools/godot
./run.sh
```

To start again, run `./run.sh` from the repository root. If you already have Godot installed on Linux or macOS, the launcher can use `godot` on your PATH when `.tools/godot` is absent. To select a specific executable, run `GODOT="/absolute/path/to/godot" ./run.sh`.

### Troubleshooting

- **Godot can’t find the project** — Extract the ZIP first and open the `simulation` folder to find `project.godot`.
- **The launcher reports `godot: not found`** — Check that `.tools/godot` exists and is executable, or set `GODOT` as shown above.
- **The camera wall runs slowly** — In [cameras.json](simulation/config/cameras.json), set `"resolution": [1280, 720]` and `"msaa": 2`, then restart the simulation. This also reduces the resolution of exported images.

## Controls

| Control | Action |
| --- | --- |
| 1 / 2 / 3 / 4 | Central junction / overview / roundabout / street level |
| 5 / 6 / 7 | Follow a vehicle from behind / in front / alongside |
| F | Follow the next vehicle |
| Left drag, wheel | Orbit and zoom |
| WASD or arrows | Pan |
| Space / N | Pause or resume / pause and advance one tick |
| Minus / plus | Change speed between 0.25× and 4× |
| P | Show or hide the scenario controls |
| C / Tab | Open or close camera feeds / next feed |
| R / H | Reset the run and clear its replay history / toggle the display |

Press **5** to follow a moving vehicle, drag horizontally to orbit and scroll to zoom. Press **6** or **7** to keep the same vehicle in view from another angle. The observer switches targets when a vehicle leaves the district. Press **1** through **4** to return to free navigation. Use **H** for an unobstructed view.

[Watch the pedestrian and motorcycle motion preview](docs/movement.mp4) · [See the vehicle and lighting previews](docs/vehicle-views.jpg)

Watch the central crossing for a full 66-second cycle to see the pedestrian interval. The HUD counts active vehicles, all pedestrians, stopped vehicles and completed trips. Vehicles leave at boundaries and spawn as entry space permits.

## Phase 3 · Watch the district

Press **C** for the camera wall or **2** for the district map with clickable camera IDs. Click a tile to enlarge it. Tab advances to the next feed. Escape returns to the wall. The scenario controls stay accessible. For a quick demonstration, trigger **Vehicle fire** at **Central east** and open **C02**.

![Eight simultaneous camera views](docs/cctv.png)

| Feed | Default placement | Sensor | Outage site |
|---|---|---|---|
| C01 | Central junction | PTZ dome | Central east |
| C02 | Hospital road | Fixed bullet | Central east |
| C03 | Lake Park entrance | Wide panorama | Central west |
| C04 | Eastern roundabout | Traffic | Central east |
| C05 | Flyover approach | PTZ dome | North east |
| C06 | North market | Low light | North west |
| C07 | South exchange | Traffic | South east |
| C08 | South west road | Thermal proxy | South west |

- With C01 or C05 enlarged, use **J / L** to pan, **I / K** to tilt and **[ / ]** to zoom. The updated image arrives on the next scheduled capture while running.
- **Coverage** draws the selected camera’s viewing frustum in the operator view. **V** clears it. The wireframe shows lens geometry, including parts occluded by buildings. It does not indicate confirmed visibility.
- **Freeze** holds the selected sensor. **Sensor outage** stops capture at the selected site. **Network outage** interrupts delivery while the local buffer continues updating. Stale images are dimmed.
- **Abstract mode** switches all cameras to anonymous image-plane points. Orange denotes vehicles and teal denotes people. **Pixel mode** restores rendered video. The abstract mode uses simulated visibility, not a trained detector.
- Tune [cameras.json](simulation/config/cameras.json) for resolution, range, pose, frame rate, latency, reliability and PTZ bounds. Placements assume the default map. If moving landmarks, update the associated mount and aim coordinates.

### Full HD capture

All eight feeds render natively at 1920 × 1080 with 4× MSAA. They sample at 5–8 Hz according to the sensor settings, independently of the monitor refresh rate. Press **Z** in an enlarged view to fill the window. The monitor scales the image to fit. Export the original pixels for vision work.

[Open a full-resolution PNG exported from C02](docs/camera-frame.png)

- **Save PNG** exports the most recent delivered frame from the selected camera. **Burst** exports up to the last six delivered frames. The number on the button shows how many are available.
- **Folder** opens the captures directory. Each export gets a separate folder under `user://captures/` containing lossless RGB PNGs and `frames.jsonl`. Files remain on disk after resetting the scene.
- Clean RGB is the default. **Sensor FX** switches on simulated sensor noise, smear, glare and compression artifacts, plus C06 low-light enhancement and C08 false colour. C08 cannot measure heat. Choose **Clean RGB** to disable these effects. Environmental conditions, including rain, fog and darkness, remain visible.
- Changing modes clears the rolling buffers. Export requires a live pixel feed. A paused simulation can still export its last delivered frame.

These are synthetic, unlabeled images. For supervised training, annotate visible targets separately. An incident in the world may be hidden or outside a particular camera’s view. Split training and validation by run or scene to avoid adjacent frames appearing in both sets. Validate on representative real footage before drawing conclusions about real-camera performance.

## Phase 2 · Try an incident

1. Open the **Scenarios** panel with P if hidden. Choose **Vehicle fire**, **Central east**, **Medium**, and **Now**. Click **Trigger incident**. Commands start on the next simulation tick. Press Space if paused.
2. Watch smoke drift and the fire engine arrive. Try a **Road closure** on **Central west** with a five-second delay. **View next** cycles through active events. Use different sites to avoid overlapping staged participants.
3. Choose weather, time and wind, then click **Apply**. **Cycle** advances a full day in four simulated minutes. Rain and storms wet the road and slow traffic. Fog reduces visibility. The storm includes lightning flashes.
4. **Replay** rebuilds the original map and runs this session's commands at their original simulation ticks, including the initial wait. **Reset run** discards this command list. Logs remain on disk.

The 23 choices cover fires, collisions, unusual driving, stalled or parked cars, closures, congestion, flooding, signal failures, pedestrian and crowd scenarios, two benign controls (steam and a bus queue) and two camera and network outages. **Random** chooses a seeded event type for the selected site. Severity affects local response, event duration or size depending on the event.

The terminal prints the evaluator log path when the first command runs. On Linux the default folder is `~/.local/share/godot/app_userdata/Nagar - Urban simulation/`. Each run writes a separate JSON Lines file. See [integration details](docs/architecture.md) for timing and fields.

## Customize

Copy [district.json](simulation/config/district.json) and run `./run.sh -- --map=/absolute/path/to/copy.json`. All fields are required. Use integer values.

- `seed` controls appearance, initial traffic and subsequent spawn choices.
- `block_m` sets junction spacing from 88 to 128 metres. The street grid has nine junctions at coordinates from −1 to 1. Positive X points east and positive Z points south.
- `gates` lists at least two distinct boundary points. One coordinate is ±2 and the other ranges from −1 to 1. Use the supplied south approach for the intended service road layout.
- `roundabout` selects one junction. `park` and `hospital` select distinct blocks by their northwest grid corner, each coordinate from −2 to 1.
- `vehicles` sets the target population from 0 to 250. `pedestrians` sets the population from 0 to 500. These are input bounds. High densities can saturate the roads or reduce performance.
- `green_seconds` is at least 5. Each direction gets green, 3 s amber and 6 s clearance. A 16 s pedestrian interval follows both directions.
- `vehicle_hz` is 20–120. `walk_hz` must be a positive divisor of it. This controls crossing and hazard decisions. Pedestrian position and gait update at the full simulation rate.

## Verify

Run these four short checks from the root with Godot 4.4.1.

```sh
./run.sh --headless --script res://tests/integration.gd
./run.sh --headless --script res://tests/movement.gd
./run.sh --headless --script res://tests/scenarios.gd
./run.sh --headless --script res://tests/cameras.gd

# Longer checks and graphical previews
./run.sh --script res://tests/frames.gd
./run.sh --script res://tests/angles.gd
./run.sh --headless --script res://tests/traffic.gd -- --seed=305
./run.sh --headless --script res://tests/traffic.gd
./run.sh --script res://tests/benchmark.gd -- --capture
```

The first four tests exit nonzero on failed checks. The movement test checks foot contact, walking speed, heading changes, rider balance at stops and roundabout banking. The benchmark opens a graphical window, warms up for 1.5 s and measures 400 frames in the central view at normal speed. Omit `-- --capture` to skip the four PNGs in the printed Godot user-data directory.

The graphical frame test checks all eight raw feeds, exports a six-frame burst and a single PNG, compares exported RGB bytes with the sensor images and exercises the optional sensor effects. It leaves test captures in the captures directory.

The angle test saves 14 PNGs in Godot’s user-data directory. The images cover three vehicle tracking angles, four other vehicle types, four city views, rain, night and the CCTV wall. The test also checks that all eight sensors deliver an image. Review the files visually for clipping, lighting and framing.

### Traffic verification

Each run below covers 120 seconds at 30 simulation ticks per second on the default district, changing only the seed. The lane-change column counts distinct vehicles observed changing lanes.

| Seed | Trips completed | Pedestrian crossings | Vehicles changing lanes | Peak stopped |
|---|---:|---:|---:|---:|
| 1357 | 73 | 19 | 31 | 61 |
| 305 | 61 | 27 | 24 | 63 |
| 60 | 66 | 27 | 29 | 64 |
| 913 | 65 | 26 | 23 | 59 |

All four runs passed the signal-entry check on every tick and the vehicle footprint and crossing conflict checks every 15 ticks. Sampling can miss brief contacts. These tests exercise ordinary traffic with scripted incidents disabled. In a short RTX 3050 Laptop GPU check, the monitor wall averaged approximately 72 display FPS with eight Full HD sensors running at their configured sample rates.

## Scope

This is a stylized procedural district with a fixed grid topology. The one-way flyover and service lane have independent boundary traffic and no ramps into the grid. The simulation uses kinematic movement with collision shapes, lane-aware junction reservations and distance-based passing rules. Walking agents follow sidewalk or crossing segments. Phase 2 uses scripted crash approaches, local emergency dispatch and approximate fire growth and suppression. Responders enter the selected road segment and use a scheduled arrival time. Overlapping scripted actors and ordinary traffic can clip. The scene does not model impact forces, damage, crowd navigation or calibrated real-world traffic volumes. Generated geometry can be replaced as art assets become available.

See [architecture and integration points](docs/architecture.md) for the phase boundaries.
