import type { AudioState, SoundName } from './types';

const GAITS = [
  { minimum: 0.25, strideMetres: 2.2, minRate: 0.9, maxRate: 1.7, beats: [0, 0.25, 0.5, 0.75] },
  { minimum: 5, strideMetres: 3.6, minRate: 1.3, maxRate: 2.2, beats: [0, 0.5] },
  { minimum: 9, strideMetres: 5.5, minRate: 1.4, maxRate: 2.3, beats: [0, 0.19, 0.39] },
  { minimum: 14, strideMetres: 7, minRate: 1.7, maxRate: 2.7, beats: [0, 0.13, 0.29, 0.43] },
] as const;

const MAX_VOICES = 24;
const BED_VOICE_LIMIT = 16;
const randomBetween = (min: number, max: number) => min + Math.random() * (max - min);

interface Bed {
  source: AudioBufferSourceNode;
  filter: BiquadFilterNode;
  gain: GainNode;
}

interface Voice {
  source: AudioScheduledSourceNode;
  nodes: AudioNode[];
}

export class GameAudio {
  private context?: AudioContext;
  private master?: GainNode;
  private buffer?: AudioBuffer;
  private wind?: Bed;
  private surroundings?: Bed;
  private voices = new Set<Voice>();
  private muted = false;
  private disposed = false;
  private world: AudioState['world'] = 'knight';
  private elapsed = 0;
  private gait = -1;
  private stridePhase = 0;
  private foot = 0;
  private breathIn = 0.8;
  private wildlifeIn = 1.5;
  private backgroundIn = 3;

  async start(): Promise<void> {
    if (this.disposed || typeof AudioContext === 'undefined') return;
    try {
      if (!this.context) {
        const context = new AudioContext();
        this.context = context;
        this.master = context.createGain();
        this.master.gain.value = this.muted ? 0 : 0.72;
        const limiter = context.createDynamicsCompressor();
        limiter.threshold.value = -12;
        limiter.ratio.value = 6;
        this.master.connect(limiter).connect(context.destination);

        this.buffer = context.createBuffer(1, context.sampleRate * 3, context.sampleRate);
        const samples = this.buffer.getChannelData(0);
        for (let i = 0; i < samples.length; i++) samples[i] = randomBetween(-1, 1);

        this.wind = this.createBed('lowpass', 500, 0, 0.07);
        this.surroundings = this.createBed('bandpass', 260, 1, 0.09);
      }
      if (this.context.state !== 'running') await this.context.resume();
    } catch {
      // Audio may be denied until another user gesture.
    }
  }

  setMuted(muted: boolean): void {
    this.muted = muted;
    if (this.context && this.master) {
      this.master.gain.setTargetAtTime(muted ? 0 : 0.72, this.context.currentTime, 0.02);
    }
  }

  setPaused(paused: boolean): void {
    if (!this.context || this.disposed) return;
    if (paused) void this.context.suspend().catch(() => {});
    else void this.start();
  }

  update(dt: number, state: AudioState): void {
    if (this.world !== state.world) {
      this.world = state.world;
      this.breathIn = 0.6;
      this.wildlifeIn = 1;
      this.backgroundIn = 1.5;
    }
    const context = this.context;
    if (context?.state !== 'running' || !this.wind || !this.surroundings) return;
    const step = Math.max(0, Math.min(dt, 0.1));
    if (!step) return;
    this.elapsed += step;
    const speed = Math.abs(state.speed);
    const rush = Math.min(speed / 20, 1);
    const desert = state.world === 'outlaw';
    const gust = 0.5 + 0.29 * Math.sin(this.elapsed * 1.1) + 0.21 * Math.sin(this.elapsed * 2.11);
    const now = context.currentTime;

    this.wind.filter.frequency.setTargetAtTime(260 + gust * 460 + rush * 1550, now, 0.09);
    this.wind.gain.gain.setTargetAtTime(0.055 + gust * 0.11 + rush * 0.18, now, 0.09);
    this.surroundings.filter.frequency.setTargetAtTime(
      desert ? 95 + gust * 55 : 380 + gust * 150, now, 0.18,
    );
    this.surroundings.gain.gain.setTargetAtTime(0.09 + gust * 0.07, now, 0.18);

    if (state.mounted) {
      this.updateHooves(step, speed, desert);
      this.breathIn -= step;
      if (this.breathIn <= 0) {
        this.horseBreath(0, rush);
        if (Math.random() < 0.14) this.snort(0.26);
        this.breathIn = randomBetween(1.6, 2.8) - rush * 0.85;
      }
    } else {
      this.gait = -1;
      this.breathIn = 0.8;
    }

    this.wildlifeIn -= step;
    if (this.wildlifeIn <= 0) {
      this.wildlife(desert);
      this.wildlifeIn = randomBetween(2.5, 6);
    }
    this.backgroundIn -= step;
    if (this.backgroundIn <= 0) {
      this.distantActivity(desert);
      this.backgroundIn = randomBetween(3.5, 7.5);
    }
  }

  play(name: SoundName): void {
    if (this.context?.state !== 'running' || this.muted) return;
    switch (name) {
      case 'mount':
        this.texture(0, 0.37, 620, 0.16);
        this.resonance(0.10, 0.2, 160, 65, 0.17, 'triangle');
        if (this.world === 'knight') this.mail(0.14, 0.6);
        this.whinny(0.22);
        break;
      case 'dismount':
        this.texture(0, 0.22, 760, 0.15);
        this.hoof(0.18, this.world === 'outlaw', 0.68);
        break;
      case 'jump':
        this.texture(0, 0.28, 920, 0.15, 'bandpass', 0.03, 310);
        this.hoof(0, this.world === 'outlaw', 1);
        this.snort(0.07, 0.19, false);
        break;
      case 'shot':
        this.texture(0, 0.23, 1950, 0.69, 'lowpass', 0.002, 360);
        this.texture(0, 0.065, 3400, 0.44, 'highpass');
        this.resonance(0, 0.22, 140, 43, 0.46, 'triangle');
        this.texture(0.32, 0.13, 1150, 0.24, 'bandpass', 0.008, 480);
        this.resonance(0.45, 0.075, 610, 230, 0.14, 'triangle');
        this.texture(0.46, 0.045, 3550, 0.21, 'highpass');
        break;
      case 'sword':
        this.texture(0, 0.24, 480, 0.47, 'bandpass', 0.087, 2300);
        this.texture(0.075, 0.16, 1100, 0.12, 'highpass', 0.03);
        break;
      case 'hit':
        this.clang(0, this.world === 'knight' ? 1 : 0.55);
        break;
      case 'lance':
        this.texture(0, 0.14, 530, 0.43, 'lowpass', 0.005, 180);
        this.resonance(0, 0.23, 132, 48, 0.32, 'triangle');
        this.texture(0.015, 0.085, 1860, 0.32);
        this.clang(0.045, 0.46);
        break;
      case 'ui':
        this.resonance(0, 0.28, 523, 523, 0.12, 'sine', 0.03);
        this.resonance(0.07, 0.39, 784, 784, 0.10, 'triangle', 0.025);
        this.resonance(0.08, 0.42, 130, 96, 0.13, 'sine', 0.035);
        break;
      case 'complete':
        [392, 494, 587, 784].forEach((frequency, index) => {
          this.resonance(index * 0.12, 0.52, frequency, frequency, 0.15, 'triangle', 0.02);
        });
        break;
    }
  }

  dispose(): void {
    if (this.disposed) return;
    this.disposed = true;
    for (const voice of this.voices) {
      voice.source.onended = null;
      voice.source.stop();
      this.releaseVoice(voice);
    }
    for (const bed of [this.wind, this.surroundings]) {
      if (!bed) continue;
      bed.source.stop();
      bed.source.disconnect();
      bed.filter.disconnect();
      bed.gain.disconnect();
    }
    this.master?.disconnect();
    if (this.context && this.context.state !== 'closed') void this.context.close().catch(() => {});
    this.context = undefined;
    this.master = undefined;
    this.buffer = undefined;
    this.wind = undefined;
    this.surroundings = undefined;
  }

  private createBed(type: BiquadFilterType, frequency: number, q: number, level: number): Bed {
    const context = this.context!;
    const source = context.createBufferSource();
    const filter = context.createBiquadFilter();
    const gain = context.createGain();
    source.buffer = this.buffer!;
    source.loop = true;
    filter.type = type;
    filter.frequency.value = frequency;
    filter.Q.value = q;
    gain.gain.value = level;
    source.connect(filter).connect(gain).connect(this.master!);
    source.start(0, randomBetween(0, this.buffer!.duration));
    return { source, filter, gain };
  }

  private updateHooves(dt: number, speed: number, desert: boolean): void {
    let gait = GAITS.length - 1;
    while (gait >= 0 && speed < GAITS[gait].minimum) gait--;
    if (gait < 0) {
      this.gait = -1;
      return;
    }
    if (this.gait !== gait) {
      this.stridePhase = 0;
      this.foot = 0;
      this.gait = gait;
    }

    const { strideMetres, minRate, maxRate, beats } = GAITS[gait];
    const rate = Math.max(minRate, Math.min(maxRate, speed / strideMetres));
    const end = this.stridePhase + dt * rate;
    let stride = 0;
    while (stride + beats[this.foot] < end) {
      const foot = this.foot;
      const delay = Math.max(0, (stride + beats[foot] - this.stridePhase) / rate);
      const weight = (0.67 + 0.11 * gait) * (foot === 0 ? 1 : 0.76);
      this.hoof(delay, desert, weight, true);
      if (!desert && (foot === 0 || gait === 3)) this.mail(delay + 0.027, weight, true);
      if (foot === 0 && gait >= 1) {
        this.texture(delay, 0.12 + 0.04 * gait, 680 + 150 * gait, 0.045 * gait,
          'bandpass', 0.04, 380, true);
      }
      this.foot = (foot + 1) % beats.length;
      if (this.foot === 0) stride++;
    }
    this.stridePhase = end - stride;
  }

  private hoof(delay: number, desert: boolean, weight: number, ambient = false): void {
    const pitch = randomBetween(0.86, 1.16);
    this.resonance(delay, 0.105, 133 * pitch, 48 * pitch, (desert ? 0.20 : 0.28) * weight,
      'triangle', 0.004, ambient);
    this.texture(delay, desert ? 0.16 : 0.09, (desert ? 1900 : 690) * pitch, 0.25 * weight,
      desert ? 'bandpass' : 'lowpass', 0.007, desert ? 930 : 460, ambient);
  }

  private mail(delay: number, weight: number, ambient = false): void {
    const pitch = randomBetween(0.9, 1.14);
    this.resonance(delay, 0.066, 2320 * pitch, 2220 * pitch, 0.036 * weight,
      'triangle', 0.003, ambient);
    this.texture(delay + 0.019, 0.047, 3050 * pitch, 0.106 * weight, 'highpass',
      0.003, 2750, ambient);
  }

  private horseBreath(delay: number, rush: number): void {
    this.texture(delay, 0.38 - rush * 0.13, 380 + 260 * rush, 0.09 + rush * 0.17,
      'bandpass', 0.085, 200, true);
    this.texture(delay + 0.19, 0.24, 230, 0.06 + rush * 0.08, 'bandpass', 0.05, 420, true);
  }

  private snort(delay: number, level = 0.23, ambient = true): void {
    this.texture(delay, 0.25, 570, level, 'lowpass', 0.016, 160, ambient);
    this.resonance(delay, 0.11, 83, 39, level * 0.38, 'triangle', 0.012, ambient);
  }

  private whinny(delay: number): void {
    this.resonance(delay, 0.25, 310, 660, 0.12, 'triangle', 0.09);
    for (let i = 0; i < 4; i++) {
      this.resonance(delay + 0.18 + i * 0.12, 0.19, 690 - i * 112, 525 - i * 103,
        0.14 - i * 0.022, 'triangle', 0.024);
    }
    this.texture(delay + 0.21, 0.40, 830, 0.12, 'bandpass', 0.065, 470);
  }

  private clang(delay: number, force: number): void {
    this.texture(delay, 0.082, 2600, 0.38 * force, 'highpass');
    const tune = randomBetween(0.92, 1.08);
    [530, 1081, 1771, 2653].forEach((frequency, index) => {
      this.resonance(delay, 0.46 - index * 0.075, frequency * tune, frequency * tune,
        (0.23 - index * 0.039) * force, 'sine');
    });
  }

  private wildlife(desert: boolean): void {
    if (desert) {
      for (let i = 0; i < 4; i++) {
        this.texture(i * 0.086, 0.047, 3900, 0.17, 'bandpass', 0.006, 4650, true);
      }
    } else {
      const pitch = randomBetween(0.82, 1.2);
      this.resonance(0, 0.13, 2080 * pitch, 2790 * pitch, 0.042, 'sine', 0.028, true);
      this.resonance(0.15, 0.19, 2940 * pitch, 1980 * pitch, 0.05, 'sine', 0.021, true);
      this.resonance(0.41, 0.102, 2510 * pitch, 2980 * pitch, 0.031, 'sine', 0.014, true);
    }
  }

  private distantActivity(desert: boolean): void {
    if (desert) {
      this.resonance(0, 1.8, 54, 43, 0.073, 'triangle', 0.44, true);
      this.texture(0, 1.65, 190, 0.24, 'lowpass', 0.33, 120, true);
      this.texture(0.35, 0.73, 525, 0.11, 'bandpass', 0.09, 270, true);
    } else {
      this.texture(0, 1.4, 420, 0.20, 'bandpass', 0.30, 280, true);
      this.texture(0.37, 1.09, 690, 0.14, 'bandpass', 0.18, 460, true);
      this.resonance(0.45, 0.65, 295, 242, 0.038, 'triangle', 0.11, true);
      this.resonance(0.66, 0.23, 1090, 1080, 0.026, 'sine', 0.009, true);
    }
  }

  private texture(delay: number, duration: number, frequency: number, level: number,
    type: BiquadFilterType = 'bandpass', attack = 0.003, endFrequency = frequency,
    ambient = false): void {
    if (!this.context || !this.buffer || !this.hasVoiceRoom(ambient)) return;
    const at = this.context.currentTime + delay;
    const source = this.context.createBufferSource();
    const filter = this.context.createBiquadFilter();
    source.buffer = this.buffer;
    filter.type = type;
    filter.Q.value = type === 'bandpass' ? 1.1 : 0;
    filter.frequency.setValueAtTime(frequency, at);
    filter.frequency.exponentialRampToValueAtTime(endFrequency, at + duration);
    source.connect(filter);
    this.schedule(source, filter, [filter], at, duration, level, attack);
    source.start(at, randomBetween(0, this.buffer.duration - duration));
    source.stop(at + duration);
  }

  private resonance(delay: number, duration: number, frequency: number, endFrequency: number,
    level: number, type: OscillatorType, attack = 0.004, ambient = false): void {
    if (!this.context || !this.hasVoiceRoom(ambient)) return;
    const at = this.context.currentTime + delay;
    const source = this.context.createOscillator();
    source.type = type;
    source.frequency.setValueAtTime(frequency, at);
    source.frequency.exponentialRampToValueAtTime(endFrequency, at + duration);
    this.schedule(source, source, [], at, duration, level, attack);
    source.start(at);
    source.stop(at + duration);
  }

  private hasVoiceRoom(ambient: boolean): boolean {
    return !this.muted && this.voices.size < (ambient ? BED_VOICE_LIMIT : MAX_VOICES);
  }

  private schedule(source: AudioScheduledSourceNode, output: AudioNode, nodes: AudioNode[],
    at: number, duration: number, level: number, attack: number): void {
    const gain = this.context!.createGain();
    gain.gain.setValueAtTime(0, at);
    gain.gain.linearRampToValueAtTime(level, at + attack);
    gain.gain.exponentialRampToValueAtTime(0.0001, at + duration);
    output.connect(gain).connect(this.master!);
    const voice = { source, nodes: [...nodes, gain] };
    this.voices.add(voice);
    source.onended = () => this.releaseVoice(voice);
  }

  private releaseVoice(voice: Voice): void {
    voice.source.disconnect();
    for (const node of voice.nodes) node.disconnect();
    this.voices.delete(voice);
  }
}
