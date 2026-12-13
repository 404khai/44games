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
/** Accelerate along the available path, not repeatedly into the blocked component of a wall. */
export function moveAtSpeed(x:number,z:number,yaw:number,speed:number,target:number,acceleration:number,dt:number,radius:number,obstacles:readonly {x:number;z:number;radius:number}[],canEnter:(x:number,z:number)=>boolean=()=>true) {
  const desired=approach(speed,target,acceleration*dt);
  const probeSpeed=Math.sign(desired)*Math.max(Math.abs(target),Math.abs(speed),Math.abs(desired));
  const probe=moveCircle(x,z,-Math.sin(yaw)*probeSpeed*dt,-Math.cos(yaw)*probeSpeed*dt,radius,obstacles,canEnter);
  const dx=probe.x-x,dz=probe.z-z,length=Math.hypot(dx,dz);
  const fraction=length>0?Math.min(1,Math.abs(desired)*dt/length):0;
  // Re-sweep the shortened path: a chord around a curved boulder is not always clear.
  const moved=moveCircle(x,z,dx*fraction,dz*fraction,radius,obstacles,canEnter);
  return {...moved,speed:groundSpeed(desired,moved.x-x,moved.z-z,dt)};
}
export const MAX_RIDE_GRADE=Math.tan(Math.PI/6);
export function terrainGrade(x:number,z:number,heightAt:(x:number,z:number)=>number) {
  const span=1.2;
  const xSlope=(heightAt(x+span,z)-heightAt(x-span,z))/(span*2);
  const zSlope=(heightAt(x,z+span)-heightAt(x,z-span))/(span*2);
  return Math.hypot(xSlope,zSlope);
}

/** A landing must be walkable and connected, not a ledge selected across a canyon wall. */
export function safeDismount(x:number,z:number,toX:number,toZ:number,obstacles:readonly {x:number;z:number;radius:number}[],heightAt:(x:number,z:number)=>number) {
  if(Math.abs(toX)>WORLD_LIMIT||Math.abs(toZ)>WORLD_LIMIT||circleBlocked(toX,toZ,.7,obstacles))return false;
  if(terrainGrade(toX,toZ,heightAt)>1||Math.abs(heightAt(toX,toZ)-heightAt(x,z))>1.5)return false;
  const moved=moveCircle(x,z,toX-x,toZ-z,.7,obstacles,(px,pz)=>terrainGrade(px,pz,heightAt)<=1);
  return Math.hypot(moved.x-toX,moved.z-toZ)<.1;
}
