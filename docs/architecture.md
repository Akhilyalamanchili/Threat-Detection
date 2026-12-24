# Simulation boundaries

The executable project lives under `simulation/`. The repository root remains available for future Python services and the monitoring application.

| Module | Owns |
| --- | --- |
| `main.gd`, `ui/hud.gd` | Spectator view, clock controls, local aggregate display |
| `config/settings.gd` | Map input checks |
| `world/simulation.gd` | Construction, deterministic tick order, privileged control API |
| `world/roads.gd` | Shared topology, A* routes, lane offsets and turn curves |
| `world/district.gd`, `world/models.gd` | Batched static meshes, signal lenses, static colliders and actor visuals |
| `traffic/signals.gd` | Per-junction phase offsets and failure state |
| `traffic/fleet.gd`, `traffic/vehicle.gd` | Spawn policy, nearby-vehicle checks, junction reservations, movement and trip measurements |
| `traffic/walkers.gd` | Pedestrian timing, path endpoints and crossing permission |

## Clock and physics

One step advances the integer tick, updates signals, moves vehicles, advances walkers on their configured divisor and emits `stepped(tick: int, seconds: float)`. Time is tick divided by vehicle frequency. Speed controls change the number of steps per physics callback. For offline evaluation, call `step()` explicitly. Rendering and physics queries run at engine frame boundaries, so multiple steps within one callback can share a rendered frame.

World units are metres. Y is up. Vehicle local +X is forward. Physics layer masks are 1 for static geometry, 2 for moving vehicles and 4 for pedestrians. The fleet writes vehicle poses. Animatable bodies allow physics queries. They do not solve dynamic crash response. Static collision geometry approximates major obstacles. Rendered pixels should drive visual occlusion tests.

## Integration sequence

1. **Phase 2, scenarios.** Schedule commands before a chosen tick. Use `set_road_closed(a: Vector2i, b: Vector2i, closed: bool) -> bool` for internal links and `set_signal_failure(k: Vector2i, failed: bool) -> bool` for signalized junctions. Closures let committed vehicles drain and reroute approaching traffic. A vehicle without an alternative waits for reopening. Signal failure holds all approaches red. Change `fleet.target` for gradual demand changes. Capture privileged ground truth after `stepped`. Record seed, map, run ID, tick and command parameters for future replay. No scenario recorder exists yet.
2. **Phase 3, sensors.** Add separate Godot camera viewports and stagger samples on the simulation clock. Keep the spectator HUD out of sensor frames. Define an observation with run ID, sensor ID, frame sequence, capture tick, calibration reference and image bytes. Send only this observation to perception. Vehicle and pedestrian UIDs are scoped by run and actor type and belong to the evaluator.
3. **Phases 4–7, agents and learning.** Place the Python communication simulator between per-camera processes. Connect frame consumers through a versioned transport adapter. Keep privileged transforms, scenario commands and event labels out of agent inputs. Introduce edge filtering, evidence fusion and learned policies in that order. Store evaluation labels separately from agent evidence.
4. **Phases 8–9, dashboard and evaluation.** Expose aggregate metrics through a backend adapter. Benchmark additional sensor views independently. Compare single-camera and cooperative runs using the same seed and command history.

These boundaries describe planned integration. The current process has no network server, external observation stream or enforced process isolation.

## Current evaluator data

`fleet.metrics() -> Dictionary` returns active `vehicles`, `stopped` (speed below 0.2 m/s), `speeds_kmh`, stopped counts by incoming link in `queues`, cumulative `wait_s` for currently active vehicles, `completed`, `mean_trip_s` for completed trips, and `vehicles_per_km` over road centreline length. Trips initially seeded mid-route measure only their remaining journey. `walkers.crossings` counts completed traversals. The local HUD reads a subset at 5 Hz.
