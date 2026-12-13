# 44games

A collection of playable browser worlds, beginning with **Saddlebound**: two peaceful horseback exploration chapters.

## Development

Requires Node.js 22+.

```sh
npm ci
npm run dev -- --host 0.0.0.0
```

## Checks and production

```sh
npm run check
npm test
npm run build
npm run preview -- --host 0.0.0.0
```

## Roaming

Start on foot next to your horse. Explore on foot or mount up, discover landmarks and ride without missions, soldiers or combat. Each chapter has a two-kilometre-wide playable area with distant scenery beyond it.

| Control | Action |
| --- | --- |
| WASD / arrow keys | Move and steer |
| E | Mount / dismount (stop first) |
| Shift | Run / gallop |
| Space | Jump while mounted |
| Q | Call your horse while on foot |
| Drag / mouse wheel | Orbit / zoom |
| C / V | Reset camera / switch camera distance |
| Escape | Pause |

Keyboard and on-screen touch controls are supported. The renderer uses WebGL 2, atmospheric sky lighting, outdoor reflections, instanced scenery and adaptive render resolution. Performance mode reduces scene density and disables shadows; software renderers use reduced detail automatically. WebGPU is not enabled because the current GLSL scenery shaders require the WebGL backend.

The game is a stylized procedural vertical slice, not a photorealistic simulation. All geometry and audio are generated locally; no game engine or asset downloads are needed at runtime. Character concept references supplied by the requester are used in the catalogue.
