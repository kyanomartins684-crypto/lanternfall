#!/bin/sh
# Copy the shared data set to both versions. Run from the project root.
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cp "$ROOT"/LanternfallShared/data/*.json "$ROOT/LanternfallGodot/data/"
for f in blocks items recipes mobs biomes; do
  cp "$ROOT/LanternfallShared/data/$f.json" "$ROOT/Packages/LanternCore/Sources/LanternCore/Resources/shared_$f.json"
done
echo "shared data copied to LanternfallGodot/data and LanternCore Resources (shared_*.json)"
