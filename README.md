# Nagar · Threat Detection

Phase 1 provides the Godot city. Phase 2 adds synthetic incidents, response, weather, replay and evaluator logs for cooperative camera experiments. Phase 3 adds eight simulated CCTV feeds. The synthetic district uses left-hand traffic and procedural models inspired by Indian streets. No camera feeds or trained models are required.

![Central junction in the running simulation](docs/central.png)

## Run

From the repository root on Linux, run `./run.sh`. The launcher uses the local, Git-ignored `.tools/godot` if present. For a fresh checkout, install Godot 4.4.1 Standard and put `godot` on PATH, or run `GODOT=/absolute/path/to/godot ./run.sh`. You can also import `simulation/project.godot` in the editor and press F5.

| Control | Action |
| --- | --- |
| 1 / 2 / 3 / 4 | Central junction / overview / roundabout / street level |
| Left drag, wheel | Orbit and zoom |
| WASD or arrows | Pan |
| Space / N | Pause or resume / pause and advance one tick |
| Minus / plus | Change speed between 0.25× and 4× |
| P | Show or hide the scenario controls |
| C / Tab | Open or close camera feeds / next feed |
| R / H | Reset the run and clear its replay history / toggle the display |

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

C08 uses false colour from visible brightness. It cannot measure heat. Weather, noise, motion smear and compression are approximate visual effects. Local recording is a rolling six-frame memory buffer per camera, discarded on reset or mode change.

## Phase 2 · Try an incident

1. Open the **Scenarios** panel with P if hidden. Choose **Vehicle fire**, **Central east**, **Medium**, and **Now**. Click **Trigger incident**. Commands start on the next simulation tick. Press Space if paused.
2. Watch smoke drift and the fire engine arrive. Try a **Road closure** on **Central west** with a five-second delay. **View next** cycles through active events. Use different sites to avoid overlapping staged participants.
3. Choose weather, time and wind, then click **Apply**. **Cycle** advances a full day in four simulated minutes. Rain and storms wet the road and slow traffic. Fog reduces visibility. The storm includes lightning flashes.
4. **Replay** rebuilds the original map and runs this session's commands at their original simulation ticks, including the initial wait. **Reset run** discards this command list. Logs remain on disk.

The 23 choices cover fires, collisions, unusual driving, stalled or parked cars, closures, congestion, flooding, signal failures, pedestrian and crowd scenarios, two benign controls (steam and a bus queue) and two future subsystem outage flags. **Random** chooses a seeded event type for the selected site. Severity affects local response, event duration or size depending on the event.

The terminal prints the evaluator log path when the first command runs. On Linux the default folder is `~/.local/share/godot/app_userdata/Nagar - Urban simulation/`. Each run writes a separate JSON Lines file. See [integration details](docs/architecture.md) for timing and fields.

## Customize

Copy [district.json](simulation/config/district.json) and run `./run.sh -- --map=/absolute/path/to/copy.json`. All fields are required. Use integer values.

- `seed` controls appearance, initial traffic and subsequent spawn choices.
- `block_m` sets junction spacing from 88 to 128 metres. The street grid has nine junctions at coordinates from −1 to 1. Positive X points east and positive Z points south.
- `gates` lists at least two distinct boundary points. One coordinate is ±2 and the other ranges from −1 to 1. Use the supplied south approach for the intended service road layout.
- `roundabout` selects one junction. `park` and `hospital` select distinct blocks by their northwest grid corner, each coordinate from −2 to 1.
- `vehicles` sets the target population from 0 to 250. `pedestrians` sets the population from 0 to 500. These are input bounds. High densities can saturate the roads or reduce performance.
- `green_seconds` is at least 5. Each direction gets green, 3 s amber and 6 s clearance. A 16 s pedestrian interval follows both directions.
- `vehicle_hz` is 20–120. `walk_hz` must be a positive divisor of it.

## Verify

Run these three short checks from the root with Godot 4.4.1.

```sh
./run.sh --headless --script res://tests/integration.gd
./run.sh --headless --script res://tests/scenarios.gd
./run.sh --headless --script res://tests/cameras.gd

# Optional longer Phase 1 checks
./run.sh --headless --script res://tests/traffic.gd
./run.sh --script res://tests/benchmark.gd -- --capture
```

The first three tests exit nonzero on failed checks. The benchmark opens a graphical window, warms up for 1.5 s and measures 400 frames in the central view at normal speed. Omit `-- --capture` to skip the four PNGs in the printed Godot user-data directory.

The original Phase 1 traffic test ran 120 simulated seconds in about 14 wall seconds without rendering. It recorded 75 completed trips, 19 pedestrian crossings, 26 vehicles changing lanes and a peak of 64 stopped vehicles. It checked signal entry every tick and vehicle footprints and crossing conflicts twice per simulated second. No violations were observed. Sampling can miss brief contacts. The graphical benchmark averaged 71.9 FPS and 30.0 ticks/s at 1280 × 800 on an RTX 3050 Laptop GPU. This measures one spectator view.

## Scope

This is a stylized procedural district with a fixed grid topology. The one-way flyover and service lane have independent boundary traffic and no ramps into the grid. The simulation uses kinematic movement with collision shapes, conservative single-vehicle junction reservations and simple passing rules. Walking agents follow sidewalk or crossing segments. Phase 2 uses scripted crash approaches, local emergency dispatch and approximate fire growth and suppression. Responders enter the selected road segment and use a scheduled arrival time. Overlapping scripted actors and ordinary traffic can clip. The scene does not model impact forces, damage, crowd navigation or calibrated real-world traffic volumes. Generated geometry can be replaced as art assets become available.

See [architecture and integration points](docs/architecture.md) for the phase boundaries.
