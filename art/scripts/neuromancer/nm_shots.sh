#!/usr/bin/env bash
# Full proof render set for the Neuromancer (Cycles CPU, no GPU on the cloud box).
#   bash art/scripts/neuromancer/nm_shots.sh [samples] [outdir]
set -euo pipefail
D=$(cd "$(dirname "$0")/../../.." && pwd)
OUT=${2:-$HOME/.capy/artifacts/captain-andre/renders/${CODE:-CAPY-31}}
S=${1:-64}
export PATH="$HOME/.local/bin:$PATH"
mkdir -p "$OUT"
cd "$D"
echo "== turntable + close-ups"
blender -b art/blender/neuromancer.blend -P art/scripts/neuromancer/nm_shots.py -- \
  out="$OUT" samples="$S"
echo "== hero views in the sheet's stance"
blender -b art/blender/neuromancer.blend -P art/scripts/neuromancer/nm_shots.py -- \
  out="$OUT" samples="$S" pose=arms shots=hero,hero_back
echo "== deck held in both hands"
blender -b art/blender/neuromancer.blend -P art/scripts/neuromancer/nm_poses.py -- \
  poses=deckhold deck="$D/game/assets/props/cyberdeck/cyberdeck.glb" out="$OUT" samples="$S"
echo "== cast lineup at one scale"
blender -b --factory-startup -P art/scripts/neuromancer/nm_lineup.py -- out="$OUT" samples="$S"
echo "== sheet comparison"
python3 art/scripts/neuromancer/nm_compare.py "$OUT/compare_sheet.png" \
  front:front,side_left:sideA,back:back,hero:hero
echo "ALL SHOTS -> $OUT"
