#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
export NAGAR_FEEDS="$PWD/.phase4/feeds"
.venv/bin/python -m phase4 --live "$NAGAR_FEEDS" --full --centre 8765 "$@" &
agents=$!
trap 'kill "$agents" 2>/dev/null || true' EXIT
trap 'exit 130' INT TERM
while kill -0 "$agents" 2>/dev/null; do
    if curl --silent --fail --noproxy '*' http://127.0.0.1:8765/state >/dev/null; then
        ./run.sh
        exit $?
    fi
    sleep 0.3
done
wait "$agents"
