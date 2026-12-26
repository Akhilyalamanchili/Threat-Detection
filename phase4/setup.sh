#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
if [ ! -x .venv/bin/python ]; then
  uv venv --python 3.12 .venv
fi
uv pip install --python .venv/bin/python --torch-backend cpu -r phase4/requirements.txt
mkdir -p .tools/models
cd .tools/models
for name in yolo11n yolo11n-pose; do
  if [ ! -f "$name.pt" ]; then
    curl -fLsS --retry 2 "https://github.com/ultralytics/assets/releases/download/v8.3.0/$name.pt" -o "$name.part"
    mv "$name.part" "$name.pt"
  fi
done
sha256sum -c <<'SUMS'
869e83fcdffdc7371fa4e34cd8e51c838cc729571d1635e5141e3075e9319dc0  yolo11n-pose.pt
0ebbc80d4a7680d14987a577cd21342b65ecfd94632bd9a8da63ae6417644ee1  yolo11n.pt
SUMS
for name in nagar-fire nagar-video; do
  if [ ! -e "$name.pt" ]; then
    cp "../../phase4/weights/$name.pt" "$name.pt"
  fi
done
