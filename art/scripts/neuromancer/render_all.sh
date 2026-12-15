#!/usr/bin/env bash
# Render the whole Neuromancer deliverable set with Cycles on CPU (no GPU on the
# cloud machine). One Blender process at a time, low sample counts, denoised.
#   bash art/scripts/neuromancer/render_all.sh [samples]
set -euo pipefail
D=$(cd "$(dirname "$0")/../../.." && pwd)
OUT=${OUT:-$HOME/.capy/artifacts/captain-andre/renders/CAPY-18}
S=${1:-30}
export PATH="$HOME/.local/bin:$PATH"
mkdir -p "$OUT"
cd "$D"
echo "== character stills"
blender -b art/blender/neuromancer.blend -P art/scripts/neuromancer/nm_render.py -- \
  shots=front,side,back,f34,b34,head,torso,closeup samples=$S out="$OUT"
echo "== deformation poses"
blender -b art/blender/neuromancer.blend -P art/scripts/neuromancer/nm_poses.py -- \
  poses=tpose,squat,overhead out="$OUT" samples=$S json="$OUT/poses_penetration.json"
echo "== deck in both hands"
blender -b art/blender/neuromancer.blend -P art/scripts/neuromancer/nm_poses.py -- \
  poses=deckhold deck="$D/game/assets/props/cyberdeck/cyberdeck.glb" out="$OUT" samples=$S
echo "== devices"
blender -b art/blender/neuromancer_cyberdeck.blend -P art/scripts/neuromancer/nm_prop_shots.py -- \
  asset=deck out="$OUT" samples=$S
blender -b art/blender/neuromancer_tablet.blend -P art/scripts/neuromancer/nm_prop_shots.py -- \
  asset=tablet out="$OUT" samples=$S
blender -b art/blender/neuromancer_dagger.blend -P art/scripts/neuromancer/nm_prop_shots.py -- \
  asset=dagger out="$OUT" samples=$S
echo "== cast lineup"
blender -b --factory-startup -P art/scripts/neuromancer/nm_lineup.py -- out="$OUT" samples=$S
echo "ALL RENDERS DONE -> $OUT"
