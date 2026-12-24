#!/bin/sh
set -eu
cd "$(dirname "$0")"
if [ -x .tools/godot ]; then
  engine=.tools/godot
else
  engine=godot
fi
exec "${GODOT:-$engine}" --path simulation "$@"
