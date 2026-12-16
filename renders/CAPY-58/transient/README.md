# Transient ceiling calibration (CAPY-58)

The working behind the 28.0 transient cap in `docs/style-guide.md` §3.5, produced by
`tools/vfx_frame_audit.gd` at the reference 60 fps:

- `sweep.txt` — the rifle flash's light swept 6.0 → 30.0 in the dark room, then 16 / 28 / 30 in the
  lit room and the night exterior. The gated columns (white-clipped, peak) never break; the
  calibration column (darkest 2%) crosses its 0.030 floor between 28.0 and 29.0.
- `matrix.txt` — the whole library, 15 effects × 3 rooms, every frame measured: 45 shots, 0 over.
- `peak_dark_muzzle_rifle_f00.png` — the rifle flash on its peak frame in the dark room: the wall it
  is pointed at goes to 0.86, the frame's darkest 2% stays at 0.002, nothing clips to white.
- `peak_dark_blast_f00.png` — the blast on its peak frame: the fireball is what fills the frame, which
  is why the frame mean is a diagnostic and not a gate.
- `peak_night_muzzle_rifle_f00.png` — the same flash on a 0.128-mean night exterior.

Regenerate any line with:

```sh
godot --path game --resolution 320x180 --fixed-fps 60 res://tools/vfx_frame_audit.tscn -- \
    room=<dark|lit|night> effect=<name> energy=<n> frames=<n> pics=1 out=<dir>
```
