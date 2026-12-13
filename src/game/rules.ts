export const WORLD_LIMIT = 1000;
export const clamp = (value: number, min: number, max: number) => Math.max(min, Math.min(max, value));
export const approach = (current: number, target: number, amount: number) => current < target ? Math.min(current + amount, target) : Math.max(current - amount, target);
export const canMount = (distance: number, speed: number) => distance < 4.5 && Math.abs(speed) < 2;
export const shortestAngle = (from: number, to: number) => Math.atan2(Math.sin(to - from), Math.cos(to - from));
type Collider = {x:number;z:number;radius:number};
export const circleBlocked = (x: number, z: number, radius: number, obstacles: readonly Collider[]) => obstacles.some(c => (x - c.x) ** 2 + (z - c.z) ** 2 < (radius + c.radius) ** 2);
const CONTACT_SKIN=1e-7;
const MIN_TRAVEL=1e-9;

function contactSlide(ux:number,uz:number,normals:readonly {x:number;z:number}[]) {
  const allowed=(x:number,z:number)=>normals.every(n=>x*n.x+z*n.z>=-MIN_TRAVEL);
  if(allowed(ux,uz))return {x:ux,z:uz};
  let x=0,z=0,best=0;
  for(const n of normals) {
    const inward=ux*n.x+uz*n.z;
    if(inward>=0)continue;
    const tx=ux-inward*n.x,tz=uz-inward*n.z,progress=tx*ux+tz*uz;
    if(progress>best&&allowed(tx,tz)){x=tx;z=tz;best=progress;}
  }
  return {x,z};
}

function slideStep(x:number,z:number,dx:number,dz:number,radius:number,obstacles:readonly Collider[],budget:number) {
  for(let contact=0;contact<4&&budget>MIN_TRAVEL;contact++) {
    const length=Math.hypot(dx,dz);
    if(length<=MIN_TRAVEL)break;
    const ux=dx/length,uz=dz/length;
    let hit=length,nx=0,nz=0,collider:Collider|undefined;
    const edgeX=ux===0?Infinity:(Math.sign(ux)*WORLD_LIMIT-x)/ux;
    const edgeZ=uz===0?Infinity:(Math.sign(uz)*WORLD_LIMIT-z)/uz;
    if(edgeX<hit){hit=Math.max(0,edgeX);nx=-Math.sign(ux);}
    if(edgeZ<hit){hit=Math.max(0,edgeZ);nx=0;nz=-Math.sign(uz);}
    for(const obstacle of obstacles) {
      const rx=x-obstacle.x,rz=z-obstacle.z,reach=radius+obstacle.radius;
      if(Math.abs(rx)>reach+hit||Math.abs(rz)>reach+hit)continue;
      const towards=-(rx*ux+rz*uz);
      if(towards<=MIN_TRAVEL)continue;
      const gap=rx*rx+rz*rz-reach*reach,discriminant=towards*towards-gap;
      if(discriminant<=0)continue;
      const distance=gap<=0?0:gap/(towards+Math.sqrt(discriminant));
      if(distance>=hit)continue;
      const normalX=rx+ux*distance,normalZ=rz+uz*distance;
      const normalLength=Math.hypot(normalX,normalZ);
      hit=distance;nx=normalX/normalLength;nz=normalZ/normalLength;collider=obstacle;
    }
    const skin=collider?CONTACT_SKIN:0;
    const travel=Math.min(budget,Math.max(0,hit-skin));
    x=clamp(x+ux*travel,-WORLD_LIMIT,WORLD_LIMIT);
    z=clamp(z+uz*travel,-WORLD_LIMIT,WORLD_LIMIT);
    budget-=travel;
    if(hit===length||budget<=MIN_TRAVEL)break;
    // Satisfy all normals at a corner together instead of sliding into the other face.
    const normals=[{x:nx,z:nz}];
    if(WORLD_LIMIT-Math.abs(x)<=CONTACT_SKIN)normals.push({x:-Math.sign(x),z:0});
    if(WORLD_LIMIT-Math.abs(z)<=CONTACT_SKIN)normals.push({x:0,z:-Math.sign(z)});
    for(const other of obstacles) {
      if(other===collider)continue;
      const rx=x-other.x,rz=z-other.z,reach=radius+other.radius+CONTACT_SKIN*2;
      if(rx*rx+rz*rz>reach*reach)continue;
      const distance=Math.hypot(rx,rz);
      if(distance>MIN_TRAVEL)normals.push({x:rx/distance,z:rz/distance});
    }
    const slide=contactSlide(ux,uz,normals),remaining=length-hit;
    dx=slide.x*remaining;dz=slide.z*remaining;
  }
  return {x,z,budget};
}

function resolveCircle(x:number,z:number,dx:number,dz:number,radius:number,obstacles:readonly Collider[],canEnter:(x:number,z:number)=>boolean,budget:number) {
  const steps=Math.max(1,Math.ceil(Math.hypot(dx,dz)/.25));
  const stepX=dx/steps,stepZ=dz/steps;
  for(let i=0;i<steps&&budget>MIN_TRAVEL;i++) {
    const next=slideStep(x,z,stepX,stepZ,radius,obstacles,budget);
    if(canEnter(next.x,next.z)){({x,z,budget}=next);continue;}
    // The terrain predicate has no contact normal; retain separate slope checks.
    if(stepX!==0&&stepZ!==0) {
      const alongX=slideStep(x,z,stepX,0,radius,obstacles,budget);
      if((alongX.x-x)*stepX+(alongX.z-z)*stepZ>0&&canEnter(alongX.x,alongX.z))({x,z,budget}=alongX);
      const alongZ=slideStep(x,z,0,stepZ,radius,obstacles,budget);
      if((alongZ.x-x)*stepX+(alongZ.z-z)*stepZ>0&&canEnter(alongZ.x,alongZ.z))({x,z,budget}=alongZ);
    }
  }
  return {x,z};
}
/** Sweep the moving circle and slide along the local tangent of each contact. */
export function moveCircle(x:number,z:number,dx:number,dz:number,radius:number,obstacles:readonly Collider[],canEnter:(x:number,z:number)=>boolean=()=>true) {
  return resolveCircle(x,z,dx,dz,radius,obstacles,canEnter,Infinity);
}
/** Gait, HUD and effects follow resolved travel, not the throttle held into a wall. */
export const groundSpeed=(requested:number,dx:number,dz:number,dt:number)=>dt>0?Math.sign(requested)*Math.hypot(dx,dz)/dt:0;
/** Accelerate along the available path, not repeatedly into the blocked component of a wall. */
export function moveAtSpeed(x:number,z:number,yaw:number,speed:number,target:number,acceleration:number,dt:number,radius:number,obstacles:readonly Collider[],canEnter:(x:number,z:number)=>boolean=()=>true) {
  const desired=approach(speed,target,acceleration*dt);
  const probeSpeed=Math.sign(desired)*Math.max(Math.abs(target),Math.abs(speed),Math.abs(desired));
  const moved=resolveCircle(x,z,-Math.sin(yaw)*probeSpeed*dt,-Math.cos(yaw)*probeSpeed*dt,radius,obstacles,canEnter,Math.abs(desired)*dt);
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
