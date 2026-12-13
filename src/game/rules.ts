export const WORLD_LIMIT = 1000;
export const clamp = (value: number, min: number, max: number) => Math.max(min, Math.min(max, value));
export const approach = (current: number, target: number, amount: number) => current < target ? Math.min(current + amount, target) : Math.max(current - amount, target);
export const canMount = (distance: number, speed: number) => distance < 4.5 && Math.abs(speed) < 2;
export const shortestAngle = (from: number, to: number) => Math.atan2(Math.sin(to - from), Math.cos(to - from));
export const circleBlocked = (x: number, z: number, radius: number, obstacles: readonly {x:number;z:number;radius:number}[]) => obstacles.some(c => (x - c.x) ** 2 + (z - c.z) ** 2 < (radius + c.radius) ** 2);
