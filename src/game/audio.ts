import type { AudioState, SoundName } from './types';
export class GameAudio {
  async start() {}
  setMuted(_muted: boolean) {}
  update(_dt: number, _state: AudioState) {}
  play(_name: SoundName) {}
  dispose() {}
}
