export const WORLD_LIMIT = 1000;
export const clamp = (value: number, min: number, max: number) => Math.max(min, Math.min(max, value));
export const approach = (current: number, target: number, amount: number) => current < target ? Math.min(current + amount, target) : Math.max(current - amount, target);
export const canMount = (distance: number, speed: number) => distance < 4.5 && Math.abs(speed) < 2;
export const shortestAngle = (from: number, to: number) => Math.atan2(Math.sin(to - from), Math.cos(to - from));
export const circleBlocked = (x: number, z: number, radius: number, obstacles: readonly {x:number;z:number;radius:number}[]) => obstacles.some(c => (x - c.x) ** 2 + (z - c.z) ** 2 < (radius + c.radius) ** 2);
/** Swept, axis-separated movement also keeps a recalled horse outside scenery. */
export function moveCircle(x:number,z:number,dx:number,dz:number,radius:number,obstacles:readonly {x:number;z:number;radius:number}[],canEnter:(x:number,z:number)=>boolean=()=>true) {
  const steps=Math.max(1,Math.ceil(Math.hypot(dx,dz)/.25));
  for(let i=0;i<steps;i++) {
    const nextX=clamp(x+dx/steps,-WORLD_LIMIT,WORLD_LIMIT),nextZ=clamp(z+dz/steps,-WORLD_LIMIT,WORLD_LIMIT);
    if(!circleBlocked(nextX,z,radius,obstacles)&&canEnter(nextX,z))x=nextX;
    if(!circleBlocked(x,nextZ,radius,obstacles)&&canEnter(x,nextZ))z=nextZ;
  }
  return {x,z};
}
/** Gait, HUD and effects follow resolved travel, not the throttle held into a wall. */
export const groundSpeed=(requested:number,dx:number,dz:number,dt:number)=>dt>0?Math.sign(requested)*Math.hypot(dx,dz)/dt:0;
export const MAX_RIDE_GRADE=Math.tan(Math.PI/6);
export function terrainGrade(x:number,z:number,heightAt:(x:number,z:number)=>number) {
  const span=1.2;
  const xSlope=(heightAt(x+span,z)-heightAt(x-span,z))/(span*2);
  const zSlope=(heightAt(x,z+span)-heightAt(x,z-span))/(span*2);
  return Math.hypot(xSlope,zSlope);
}
