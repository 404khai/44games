#!/usr/bin/env bash
# Full proof render set for the Neuromancer (Cycles CPU, no GPU on the cloud box).
#   bash art/scripts/neuromancer/nm_shots.sh [samples] [outdir]
set -euo pipefail
D=$(cd "$(dirname "$0")/../../.." && pwd)
OUT=${2:-$HOME/.capy/artifacts/captain-andre/renders/${CODE:-CAPY-39}}
S=${1:-64}
export PATH="$HOME/.local/bin:$PATH"
mkdir -p "$OUT"
cd "$D"
echo "== orthographic turnaround (flat, sheet-like light)"
blender -b art/blender/neuromancer.blend -P art/scripts/neuromancer/nm_shots.py -- \
  out="$OUT" samples="$S" flat=1 shots=front,side_left,side_right,back
echo "== close-ups and hero three-quarter"
blender -b art/blender/neuromancer.blend -P art/scripts/neuromancer/nm_shots.py -- \
  out="$OUT" samples="$S" shots=hero,hero_back,head,head_side,pack,pack_side,boots,boots_side,torso
echo "== hero views in the sheet's stance"
blender -b art/blender/neuromancer.blend -P art/scripts/neuromancer/nm_shots.py -- \
  out="$OUT" samples="$S" pose=arms shots=hero,hero_back
echo "== deck held in both hands"
blender -b art/blender/neuromancer.blend -P art/scripts/neuromancer/nm_poses.py -- \
  poses=deckhold deck="$D/game/assets/props/cyberdeck/cyberdeck.glb" out="$OUT" samples="$S"
echo "== cast lineup at one scale"
blender -b --factory-startup -P art/scripts/neuromancer/nm_lineup.py -- out="$OUT" samples="$S"
echo "== sheet comparison"
SHOT_DIR="$OUT" python3 art/scripts/neuromancer/nm_compare.py "$OUT/compare_sheet.png" \
  front:front,side_left:sideA,back:back,hero:hero
echo "ALL SHOTS -> $OUT"
