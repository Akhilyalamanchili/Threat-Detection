#!/bin/sh
set -eu
cd "$(dirname "$0")"
port=${PORT:-8766}
centre=8765
if [ "$port" = "$centre" ]; then
    centre=8767
fi
exec python -m phase4 --web "$port" --centre "$centre" --full
