#!/bin/sh
# Run X Road Racer from this directory.
# Uses the Godot binary in tools/ if present, otherwise one on PATH.
set -eu
DIR=$(dirname "$0")
GODOT=""
if [ -f "$DIR/tools/Godot_v4.5-stable_linux.x86_64.zip" ]; then
  echo "The Godot zip in tools/ is not the extracted binary; extract it first." >&2
  exit 1
fi
for candidate in "$DIR/tools/Godot_v4.5-stable_linux.x86_64" "$DIR/tools/godot" "$DIR/godot"; do
  if [ -x "$candidate" ]; then GODOT="$candidate"; break; fi
done
if [ -z "$GODOT" ]; then GODOT=$(command -v godot || true); fi
if [ -z "$GODOT" ]; then
  echo "No Godot binary found. Place the Godot 4.5 binary in tools/ or on PATH." >&2
  exit 1
fi
exec "$GODOT" --path "$DIR" "$@"
