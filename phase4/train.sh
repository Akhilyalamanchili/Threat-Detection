#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
export NAGAR_TRAIN="${NAGAR_TRAIN:-$PWD/.phase4/training-clips}"
unset NAGAR_FEEDS
./run.sh --script res://tests/training.gd
.venv/bin/python -m phase4.train_fire "$NAGAR_TRAIN"
.venv/bin/python -m phase4.train_video "$NAGAR_TRAIN"
