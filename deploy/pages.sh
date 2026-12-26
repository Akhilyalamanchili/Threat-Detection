#!/bin/sh
# Run from the repository root with phase4/setup.sh complete and onnx installed.
set -eu
out=${1:?Supply a Pages output directory}
mkdir -p "$out"
cp .phase4/web/index.* "$out/"
.tools/godot --headless --path simulation --export-pack Web "$(realpath "$out")/index.pck"
cp deploy/pages/* "$out/"
touch "$out/.nojekyll"
sed -i -E "s/\"index.pck\":[0-9]+/\"index.pck\":$(wc -c < "$out/index.pck")/" "$out/index.html"
sed -i '/<head>/a <link rel="stylesheet" href="camera.css"><script defer src="camera.js"></script>' "$out/index.html"
npm install --no-audit --no-fund --prefix .tools/browser onnxruntime-web@1.22.0
runtime=.tools/browser/node_modules/onnxruntime-web
cp "$runtime"/dist/ort.wasm.min.js "$runtime"/dist/ort-wasm-simd-threaded.mjs "$runtime"/dist/ort-wasm-simd-threaded.wasm "$out/"
.venv/bin/python deploy/export_browser.py "$out"
