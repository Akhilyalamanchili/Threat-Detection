# Nagar · Threat Detection

Phase 1 provides a runnable Godot city for future cooperative camera experiments. The synthetic district uses left-hand traffic and procedural models inspired by Indian streets. No camera feeds or trained models are required.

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
| R / H | Rebuild the seeded district / toggle the display |

Watch the central crossing for a full 66-second cycle to see the pedestrian interval. The HUD counts active vehicles, all pedestrians, stopped vehicles and completed trips. Vehicles leave at boundaries and spawn as entry space permits.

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

Run from the root with Godot 4.4.1.

```sh
./run.sh --headless --script res://tests/integration.gd
./run.sh --headless --script res://tests/traffic.gd
./run.sh --script res://tests/benchmark.gd -- --capture
```

The first two tests exit nonzero on failed checks. The benchmark opens a graphical window, warms up for 1.5 s and measures 400 frames in the central view at normal speed. Omit `-- --capture` to skip the four PNGs in the printed Godot user-data directory.

The default test ran 120 simulated seconds in about 14 wall seconds without rendering. It recorded 75 completed trips, 19 pedestrian crossings, 26 vehicles changing lanes and a peak of 64 stopped vehicles. It checked signal entry every tick and vehicle footprints and crossing conflicts twice per simulated second. No violations were observed. Sampling can miss brief contacts. The graphical benchmark averaged 71.9 FPS and 30.0 ticks/s at 1280 × 800 on an RTX 3050 Laptop GPU. This measures one spectator view.

## Scope

This is a stylized procedural district with a fixed grid topology. The one-way flyover and service lane have independent boundary traffic and no ramps into the grid. The simulation uses kinematic movement with collision shapes, conservative single-vehicle junction reservations and simple passing rules. Walking agents follow sidewalk or crossing segments. The scene does not model impact forces, damage, crowd navigation or calibrated real-world traffic volumes. Generated geometry can be replaced as art assets become available.

See [architecture and integration points](docs/architecture.md) for the phase boundaries.
