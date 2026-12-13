export const WORLD_LIMIT = 1000;
export const clamp = (value: number, min: number, max: number) => Math.max(min, Math.min(max, value));
export const approach = (current: number, target: number, amount: number) => current < target ? Math.min(current + amount, target) : Math.max(current - amount, target);
export const canMount = (distance: number, speed: number) => distance < 4.5 && Math.abs(speed) < 2;
export const canHit = (distance: number, facingDot: number, kind: 'shot' | 'sword' | 'lance') => distance < (kind === 'shot' ? 52 : kind === 'lance' ? 10 : 7) && facingDot > (kind === 'shot' ? 0.82 : -0.25);
export const shortestAngle = (from: number, to: number) => Math.atan2(Math.sin(to - from), Math.cos(to - from));
