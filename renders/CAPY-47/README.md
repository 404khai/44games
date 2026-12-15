# CAPY-47 proof set — thermal, night vision and the scan pulse

Everything here was produced by this thread: `game/tools/vision_capture.tscn` builds a dark service
corridor and a lit hall out of real geometry (with collision, so the heat pass's occlusion rays and
the pulse's rays are real), parses three WARDENs into each, drops the real player with the real
`VisionRig` into them, and writes one PNG per mode at 1280×720.

Rendered with Godot 4.7.2 **Forward+ on software Vulkan (lavapipe)** — this machine has no GPU, so a
frame takes seconds rather than milliseconds. Nothing in the set is composited by hand; every frame
is a screen grab of the game's own viewport after `RenderingServer.frame_post_draw`.

```
godot --path game --resolution 1280x720 res://tools/vision_capture.tscn -- out=<dir>
```

## The frames

| File | What it shows |
|---|---|
| `01_corridor_eye.png` | The corridor as the player sees it: two failing strips, three WARDENs down the deck. The reference frame for the next two. |
| `02_corridor_thermal.png` | The same corridor in thermal. Killshot and both WARDENs read hot at their own body temperature; the deck, walls and fog fall to the cold floor of the ramp; the 19 m strip lamp reads warm because it is. |
| `03_corridor_night.png` | The same corridor through the intensifier: the gain lifts the shadow detail off the floor, the strips bloom, grain is visible, the faceplate bends the edges. |
| `04_room_eye.png` | The lit hall under four strips: the frame the two sensors have to survive. |
| `05_room_thermal.png` | The hall in thermal: three WARDENs and the runner hot against violet-blue masonry, the strip fixtures warm, everything else flat cold. |
| `06_room_night.png` | The hall through the intensifier: automatic brightness control pulls the gain to its floor, so the picture flattens toward mid green and the bodies read as silhouettes — a real intensifier pointed at a lit room. |
| `07_pulse_wave.png` | The scan pulse leaving the runner: the shell and the deck ring expanding, drawn through the partition because the pulse is an emission. |
| `08_pulse_through_wall.png` | The pulse's payoff: three WARDENs caged in cyan through geometry, and the HUD's scan panel carrying `SCAN // 03 CONTACTS`, `R 18 M // FIRM`, each with callsign, archetype, range and the confidence bar. |
| `09_corpse_cooling.png` | A WARDEN four minutes dead. He is still a shape in the corridor but he has left the hot band: the corpse's temperature follows the exponential in `docs/vision-modes.md` §1. |

`07` and `08` are slowed for a still: `travel_seconds` is raised to 24 s and `hold_seconds` to 60 s
so two consecutive frames catch the wave mid-flight and then what it resolved. The shipped values are
0.7 s and 4 s.

## Measured luminance (Rec.709 luma on the display-encoded frame, sRGB)

| Frame | Mean | Peak | What the number says |
|---|---|---|---|
| `01_corridor_eye` | 0.079 | 0.907 | A dark corridor: below the style guide's interior band by design. |
| `02_corridor_thermal` | 0.074 | 0.907 | The corridor's cold body sits at a floor taken from the heat pass's coverage, so the deck and walls read as structure in cold violet and the bodies are the only thing in the hot band. |
| `03_corridor_night` | 0.111 | 0.907 | The tube lifts the same frame by 41% mean while the shadows come up several stops — the knee trades highlights for shadow detail. |
| `04_room_eye` | 0.362 | 0.907 | A lit room: five times the corridor's light. |
| `05_room_thermal` | 0.113 | 0.907 | Unchanged by the room's lighting, which is the point: a thermal picture is not a photograph. |
| `06_room_night` | 0.176 | 0.907 | The gain floors at 1× and the knee flattens the frame: 0.363 → 0.177 mean, no clipping. A dark room is lifted; a bright room is washed. |
| `07_pulse_wave` | 0.362 | 0.907 | The wave over the lit hall. |
| `08_pulse_through_wall` | 0.375 | 0.907 | Cages and panel over the same hall. |
| `09_corpse_cooling` | 0.082 | 0.907 | The corridor after the kill, with one less hot body in frame. |

Peak is 0.907 in every frame because the brightest thing in each is the HUD's own acid type, not the
world: nothing in the world clips, which is the style guide's §3.5 rule.

The suite (`game/tests/vision_test.tscn`, 89 checks) is where the *sensor* behaviour is asserted
rather than eyeballed: a runner's body in the hot band and masonry in the cold, a corpse cooling
through both, the heat pass's cull layer and occlusion, the intensifier lifting a 0.035 frame ×6.9
and not clipping a 0.98 one, and the pulse resolving inside its radius through a wall and not
outside it.
