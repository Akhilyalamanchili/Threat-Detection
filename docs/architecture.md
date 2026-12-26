# Simulation boundaries

The executable project lives under `simulation/`. The optional [Phase 4 Python service](phase4.md) lives in `phase4/`. The bridge in `simulation/sensors/bridge.gd` subscribes to delivered image observations.

| Module | Owns |
| --- | --- |
| `main.gd`, `ui/hud.gd`, `ui/tracking.gd` | Spectator view, clock controls, local aggregate display |
| `scenarios/director.gd` | Tick scheduling, effects, replay commands and evaluator logs |
| `scenarios/incident.gd`, `scenarios/atmosphere.gd` | Staged actor poses, emergency vehicles, particles, weather and lighting |
| `ui/scenarios.gd` | Privileged scenario controls and spectator focus |
| `sensors/network.gd`, `sensors/sensor.gd` | Independent capture, bounded buffers, line-of-sight and delivery |
| `ui/monitors.gd` | Map pins, monitor wall and PTZ controls |
| `config/settings.gd` | Map input checks |
| `world/simulation.gd` | Construction, deterministic tick order, privileged control API |
| `world/roads.gd` | Shared topology, A* routes, lane offsets and turn curves |
| `world/district.gd`, `world/models.gd` | Batched static meshes, signal lenses, static colliders and actor visuals |
| `world/car_shell.gd`, `world/running_gear.gd` | Cached car geometry, wheel animation and vehicle lamps |
| `world/pavement.gdshader`, `world/glazing.gdshader` | Textured asphalt, wet-weather response and lit windows |
| `traffic/signals.gd` | Per-junction phase offsets and failure state |
| `traffic/fleet.gd`, `traffic/vehicle.gd` | Spawn policy, nearby-vehicle checks, junction reservations, movement and trip measurements |
| `world/gait.gd`, `world/motorcycle.gd` | Foot placement, articulated strides, rider posture and lean |
| `traffic/walkers.gd` | Pedestrian timing, path endpoints and crossing permission |

## Clock and physics

One step advances the integer tick, updates signal clocks, applies scenario commands and effects, moves vehicles, checks pedestrian decisions on their configured divisor, moves walkers every tick and emits `stepped(tick: int, seconds: float)`. Time is tick divided by vehicle frequency. Speed controls change the number of steps per physics callback. For offline evaluation, call `step()` explicitly. Rendering and physics queries run at engine frame boundaries, so multiple steps within one callback can share a rendered frame.

World units are metres. Y is up. Vehicle local +X is forward. Physics layer masks are 1 for static geometry, 2 for moving vehicles and 4 for pedestrians. The fleet writes vehicle poses. Animatable bodies allow physics queries. They do not solve dynamic crash response. Static collision geometry approximates major obstacles. Rendered pixels should drive visual occlusion tests.

## Traffic and rendering

The fleet controller combines a speed-dependent following gap with the estimated stopping distance of the leader. Acceleration changes progressively except when a hard stop is required. A 22 m smoothstep moves vehicles between lanes. Both lanes participate in following checks during the merge. Waiting vehicles hold 2.4 m behind the start of the junction curve to leave clearance for long vehicles. The reservation dictionary maps each junction to an array of active vehicles. Opposing or adjacent straight lanes can proceed together. Turns and roundabout entries are exclusive.

Pedestrians check signals and nearby hazards at walk_hz. Their root poses advance at vehicle_hz, with acceleration and bounded turns at path ends. The gait rig advances by actual travel distance. It solves the thigh and shin angles against a stance or swing target, and coordinates arm swing with the opposite leg. Scripted scenario walkers use the same rig while their event supplies the path.

Roundabout approaches use lane-specific radii and tangent joins. A motorcycle slows for the circle. Its visual rig derives lean from speed and yaw rate, keeps the hands on the steering grips and lowers one boot as speed approaches zero. The collision body remains upright. Rider balance is an animation approximation.

The running gear derives wheel rotation from distance and front-wheel steering from heading change. Brake lamps follow deceleration and stopping. Turn indicators follow merge and junction intent. The tracking camera uses terrain and traffic raycasts to adapt its framing. None of these display systems writes vehicle positions or changes the CCTV poses.

## Integration sequence

1. **Phase 2, implemented.** Call `sim.scenarios.schedule(kind, site, severity, delay_s)` or `climate(weather, hour, cycle, wind)` from the privileged controller. A zero delay means the next tick. Site indexes 0–5 follow the order in Director.SITES. Severity ranges from 1 to 3. The director applies `set_road_closed` and `set_signal_failure`, maintains local traffic controls, and removes them at expiry. Overlapping closures persist until the last owner ends. Internal links can close only if an alternate route exists. Existing vehicles on that link remain under fleet control.
2. **Phase 3, implemented.** Each sensor has a dedicated SubViewport and Camera3D sharing the world. Only world layer 1 is rendered. The outer HUD, debug frustums and spectator precipitation remain outside the sensor images. Each feed bypasses its optics shader in clean, dry conditions. Rain and optional sensor effects activate the shader. Subscribe to the sensor’s `observation(packet)` signal for delivered observations.
3. **Phases 4–7, agents and learning.** Place the Python communication simulator between per-camera processes. Connect frame consumers through a versioned transport adapter. Keep privileged transforms, scenario commands and event labels out of agent inputs. Introduce edge filtering, evidence fusion and learned policies in that order. Store evaluation labels separately from agent evidence.
4. **Phases 8–9, dashboard and evaluation.** Expose aggregate metrics through a backend adapter. Benchmark additional sensor views independently. Compare single-camera and cooperative runs using the same seed and command history.

Phases 4 onward describe planned integration. The current process has no network server, external observation stream or enforced process isolation.

## Current evaluator data

`fleet.metrics() -> Dictionary` returns active `vehicles`, `stopped` (speed below 0.2 m/s), `speeds_kmh`, stopped counts by incoming link in `queues`, cumulative `wait_s` for currently active vehicles, `completed`, `mean_trip_s` for completed trips, and `vehicles_per_km` over road centreline length. Trips initially seeded mid-route measure only their remaining journey. `walkers.crossings` counts completed traversals. The local HUD reads a subset at 5 Hz.

## Scenario data and replay

The director stores resolved command types and absolute ticks in memory. Replay reconstructs the seeded simulation and reuses these commands. It does not restore spectator controls or read old runs from disk. Scripted actors use IDs local to an event and are separate from the ordinary fleet and walker totals. The renderer never supplies inputs to the event schedule. Offline runs can call `setup(config, false)` to skip visual nodes.

The `recorded(record: Dictionary)` signal and `user://events-*.jsonl` are privileged evaluator outputs. The first file row contains the schema version and map, including seed. Later rows contain the simulation tick, seconds and phase. Environment rows embed the applied command. Incident rows include ID, type, site, world coordinates in metres, severity, staged actor IDs, benign flag, start and end ticks, response type and elapsed arrival time, spread level, closure status and outcome. Phases include started, impact, spread, suppression, arrived, ended and interrupted. A clean reset interrupts unfinished incidents. These records are synthetic labels. Do not feed them into future perception or inference.

The `available("Sensor outage", site)` and `available("Network outage", site)` methods return false during a scheduled fault at that site. The sensor network polls both flags. Capture continues locally during a network outage. Pending deliveries are discarded on failure and historical frames are not retransmitted.

## Sensor interface

The camera configuration uses grid-relative X/Z anchors, metre offsets and metre aim vectors relative to the anchor. Horizontal FOV is in degrees. Vertical FOV follows from the viewport aspect ratio. The near and far planes clip pixel rendering. Useful range limits abstract detections; pixels can still show distant scenery.

Sampling uses staggered simulation ticks and at most one current image per camera per rendered frame. At high time scales missed captures are skipped. Delivered packets carry sensor ID, sequence, simulation tick, lens pose, horizontal FOV, resolution and either an Image or anonymous detections. Sequence numbers restart on reset. Each simulation instance assigns a new run ID shared by sensor packets and the evaluator log header. The future transport adapter should serialize these Godot types. Frames in the ring buffer and packets share references and consumers should treat them as read-only.

Abstract mode samples candidate centres, checks the view frustum and range, then requires the first physics hit to be the same body. Approximate colliders include tree crowns and major structures. Distance and weather affect dropout, and configurable noise shifts image coordinates. No actor IDs, incident types or simulator positions are emitted in the detection list. Thin geometry, partial visibility and smoke can differ from rendered pixels. This mode still runs in the visual simulation. Headless checks exercise geometry and abstract delivery only.

## Camera exports

The monitor panel uses the original observation images. It scales the display independently of sensor resolution. The local ring retains captures even when the network is unavailable. A separate list holds references to the last six delivered pixel frames. Delivery interruptions clear this list to prevent exporting stale or undelivered frames.

The export worker takes a snapshot of the selected packets and converts a private copy of each image to RGB8 before lossless PNG encoding. It accepts one job at a time. The manifest maps files to run ID, camera ID, sequence, capture tick, simulated seconds, image dimensions, horizontal FOV, active profile, world-space optical centre in metres and camera-to-world quaternion in XYZW order. Godot camera forward is local −Z and up is +Y. The exporter does not include operator overlays, scenario names or evaluator labels. Match the run ID and tick to a separate evaluator log for analysis.
