# Nagar hackathon demo

The deployment archive includes the Godot WebGL export, browser dashboard, Python camera service and four model checkpoints. Use one running instance and one simulation tab per demonstration. Multiple observers can open the monitor. Separate simultaneous simulations require separate instances.

## Local demo

From the unpacked archive, with Python 3.12 and uv installed, run

```sh
uv venv --python 3.12
. .venv/bin/activate
uv pip install --torch-backend cpu -r phase4/requirements.txt
sh start.sh
```

Open [the simulation](http://127.0.0.1:8766/) on a WebGL 2 capable computer. Select **Command centre** to open [the monitor](http://127.0.0.1:8766/monitor) in a second window. Keep both windows visible. Leave detection enabled. Select Vehicle fire, Central east and Trigger incident. Examine the evidence and camera labels on the monitor. Press C for the camera wall and click a tile to enlarge it. Detection rates and labels vary by run.

Use **Run all scenarios** to cycle through all 23 events at the chosen severity. **Stop sequence** lets the current event finish. Click the alert above the city to open the reporting feed. On the monitor, enable **Sound on** for a chime on new reports, corroboration and feed faults. Click a camera message to inspect the sender. A receipt means the peer processed a frame after the request. Corroboration requires its own matching detection.

## Hosted demo

Build the Dockerfile at the root of the unpacked archive on a Linux CPU container host. Use a single replica with a long-running process, a writable filesystem and an HTTPS reverse proxy. Configure the host's access controls for the judges. Set NAGAR_PUBLIC_ORIGIN to the exact external HTTPS origin, such as https://demo.example.org, and PORT to the container port assigned by the platform. Expose only PORT. Use / as the readiness probe. The monitor shares the same HTTPS origin at /monitor. The separate local command centre port stays on loopback.

The public-origin setting enables the external listener and JPEG uploads. Use a fresh instance per event. Participants sharing an instance can see all incident records for that instance. Evidence persists in .phase4/evidence for the life of the writable storage. Only synthetic simulation data is intended for this demo.

## How the demo works

Vision and tracking models run on the host. The browser renders the city. LangGraph combines the review steps using camera labels and scene estimates. A fire subtype disagreement is marked for review. A constant-velocity calculation flags possible trajectory conflicts up to two simulated seconds ahead.

A corroborated report can release a matching simulated unit within 12 metres of the estimated point. The scenario timer releases the unit after seven simulated seconds if no matching report arrives. No external emergency service is contacted.

Reports work offline after installation. To add local narration, set NAGAR_OLLAMA_MODEL to an installed text model before starting the server. Ollama must be reachable at 127.0.0.1:11434 from the Python process. Only structured observations are submitted. Reopen the incident to see a completed summary. An unavailable model leaves the deterministic report in place.

## GitHub Pages

The static site runs two ONNX detectors in a browser worker. Open **Camera AI** to see annotated frames. Model files and the runtime add about 31 MiB before compression. Camera frames stay in the tab. Tracking, agent messages, dispatch based on corroboration and saved evidence require the Python service.

To rebuild from the repository root, install Godot 4.4.1 with Web export templates at the standard location, place its executable at .tools/godot and install npm and uv. Run the following commands and publish the contents of .phase4/pages at the root of the gh-pages branch.

```sh
sh phase4/setup.sh
uv pip install --python .venv/bin/python onnx==1.17.0
mkdir -p .phase4/web
.tools/godot --headless --path simulation --export-release Web
sh deploy/pages.sh .phase4/pages
```
