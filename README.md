# 44games

A collection of playable browser worlds, beginning with **Saddlebound**: two atmospheric horseback adventures.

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

The game is a stylized procedural vertical slice, not a photorealistic simulation. All geometry and audio are generated locally; no game engine or asset downloads are needed at runtime. Character concept references supplied by the requester are used in the catalogue.
