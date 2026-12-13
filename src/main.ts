import './style.css';
import { createIcons, ArrowUpRight, ArrowRight, ArrowLeft, Volume2, VolumeX, Settings2, X, Wind, Play, Check, Pause, CircleHelp, Mountain, Sun, Bookmark, Eye, EyeOff } from 'lucide';
import type { RidingGame, GameSettings, HudState } from './game/engine';
import type { WorldId } from './game/types';
import { gaitAt } from './game/gait';

const app = document.querySelector<HTMLDivElement>('#app')!;
const icon = (name:string, cls='') => `<i data-lucide="${name}" class="${cls}"></i>`;
const icons = () => createIcons({icons:{ArrowUpRight,ArrowRight,ArrowLeft,Volume2,VolumeX,Settings2,X,Wind,Play,Check,Pause,CircleHelp,Mountain,Sun,Bookmark,Eye,EyeOff}});
function readStore<T>(key:string,fallback:T):T {try{return JSON.parse(localStorage.getItem(key)||'null')??fallback;}catch{return fallback;}}
function save(key:string,value:unknown){try{localStorage.setItem(key,JSON.stringify(value));}catch{/* Private browser storage is optional. */}}
let settings:GameSettings = {...{muted:false,quality:'high',sensitivity:1},...readStore<Partial<GameSettings>>('44-settings',{})};
let game:RidingGame|null=null, currentWorld:WorldId='outlaw', heroWorld:WorldId='outlaw', collection=false;
const touchInput = matchMedia('(pointer: coarse)');
const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)');
const worldIds:WorldId[] = ['outlaw','knight'];
const cardinals=['N','NW','W','SW','S','SE','E','NE'];
const turn=2*Math.PI;
const compassArc=Math.PI*0.4;
let toastTimer:ReturnType<typeof setTimeout>;
const stories = {
  outlaw:{name:'The Outlaw',place:'The Ashen Expanse',chip:'Desert',short:'Ride across open sands and through the desert canyons.',number:'01',tag:'DESERT FRONTIER'},
  knight:{name:'The Knight',place:'The Verdant March',chip:'Highlands',short:'Follow your own trail into the green highlands.',number:'02',tag:'GREEN HIGHLANDS'}
};
function toast(message:string){
  const el=document.querySelector<HTMLElement>('#toast')!;
  el.textContent=message;el.classList.add('show');
  clearTimeout(toastTimer);toastTimer=setTimeout(clearToast,3200);
}
function clearToast(){
  clearTimeout(toastTimer);
  const el=document.querySelector('#toast');
  el?.classList.remove('show');
  if(el)el.textContent='';
}
function reveal(selector:string){
  const target=app.querySelector<HTMLElement>(selector);
  target?.focus({preventScroll:true});
  target?.scrollIntoView({behavior:reducedMotion.matches?'instant':'smooth'});
}
function logo(){return `<a class="brand" href="#" aria-label="44games home"><span class="brand-mark">44<span>↗</span></span><span class="brand-word">games<span>GOOD WORLDS. GREAT ESCAPES.</span></span></a>`;}
function renderMenu(){
  resetRideCues();
  releaseJoystick?.();releaseJoystick=null;
  game?.dispose();game=null;gameScreen=null;document.body.classList.remove('playing','hide-roam-hud');
  clearToast();
  const saved=readStore<boolean>('44-saved',false);
  app.innerHTML=`<div class="site-shell">
    <header class="site-header">${logo()}<nav aria-label="Main navigation"><button class="nav-link ${!collection?'active':''}" data-nav="discover" aria-pressed="${!collection}">Discover<span class="nav-dot"></span></button><button class="nav-link ${collection?'active':''}" data-nav="collection" aria-pressed="${collection}">My collection<span class="collection-count" aria-label="${saved?'1 saved game':'0 saved games'}">${saved?'01':'00'}</span></button></nav><div class="header-right"><span class="tiny-label">A LITTLE ESCAPE GOES A LONG WAY.</span><button class="icon-button" data-action="settings" aria-label="Open settings">${icon('settings-2')}</button></div></header>
    <main><section class="hero ${heroWorld}" aria-label="Saddlebound featured game">
      <div class="hero-landscape"></div><div class="hero-shade"></div><div class="hero-grain"></div>
      <div class="hero-art"><img src="/art/${heroWorld}.webp" alt="${heroWorld==='outlaw'?'A cloaked outlaw galloping on a chestnut horse':'A blue-armored knight with shield and lance on horseback'}"/></div>
      <div class="hero-content"><div class="overline"><span class="live-dot"></span> A 44GAMES ORIGINAL <span class="overline-rule"></span> VOL. 001</div><p class="hero-kicker">LEAVE THE EVERYDAY BEHIND.</p><h1>Saddlebound<span class="title-star">✳</span></h1><p class="hero-tagline">Two worlds. Ride your own way.</p><p class="hero-description">Mount up, pick a direction, and see what’s over the next ridge.</p><div class="hero-actions"><button class="button primary" id="hero-play">${icon('play')} Ride the ${stories[heroWorld].chip.toLowerCase()} ${icon('arrow-up-right')}</button><button class="text-button" id="explore">Choose a world ${icon('arrow-right')}</button></div><div class="hero-meta"><span>${icon('compass')} FREE ROAM</span><span class="meta-separator"></span><span>PLAY IN YOUR BROWSER</span></div></div>
      <div class="hero-location"><span class="location-cross">+</span><div><span class="tiny-label">SOMEWHERE WORTH GETTING LOST</span><span id="hero-place">${stories[heroWorld].place}</span></div></div>
      <div class="hero-bottom"><span class="hero-bottom-label"><span class="live-dot"></span> SELECT A WORLD</span><div class="world-switch" role="group" aria-label="Featured world">${worldIds.map(id=>`<button data-hero="${id}" aria-pressed="${heroWorld===id}">${stories[id].chip}</button>`).join('')}</div></div>
    </section>
    <section class="worlds-section" id="worlds" aria-labelledby="worlds-title"><div class="section-heading"><div><div class="overline muted">SADDLEBOUND · FREE ROAM</div><h2 id="worlds-title" tabindex="-1">${collection?'My collection':'Choose a world'}</h2></div><p>${collection?(saved?'Saddlebound is saved. Pick a world to ride.':'No saved games yet. You can still ride either world.'):'No missions. No set route. Just you and the horizon.'}</p></div>
    <div class="story-grid">${worldIds.map(id=>{const s=stories[id];return `<article class="story-card ${id}"><div class="story-background"></div><div class="story-overlay"></div><div class="story-top"><span class="chapter-label">WORLD ${s.number}</span><span class="story-symbol">${icon(id==='outlaw'?'sun':'mountain')}</span></div><img class="story-character" src="/art/${id}.webp" alt="${s.name} character concept" loading="lazy"/><div class="story-info"><span class="tiny-label">${s.tag}</span><h3>${s.name}</h3><p>${s.short}</p><button class="story-play" data-play="${id}">Ride the ${s.chip.toLowerCase()} ${icon('arrow-right')}</button></div></article>`;}).join('')}</div>
    <div class="worlds-footnote"><span>${icon('wind')} Feel the wind. Find your own way.</span><span class="small-caps">BUILT FOR THE WANDERERS AMONG US.</span></div></section>
    <section class="collection-banner"><div class="banner-symbol">44<span>↗</span></div><div><div class="overline muted">THIS IS ONLY THE BEGINNING</div><h2>One place. A world of possibilities.</h2><p>A growing collection of little escapes. Made to be played, not scrolled past.</p></div><button class="text-button" id="save-game">${icon(saved?'check':'bookmark')} ${saved?'Remove from collection':'Save to collection'}</button></section>
    </main><footer><span>© ${new Date().getFullYear()} 44games</span><span class="footer-center">MADE WITH CURIOSITY. PLAYED WITHOUT LIMITS.</span><button id="credits">About this world ${icon('arrow-up-right')}</button></footer>
  </div>`;
  app.querySelectorAll<HTMLButtonElement>('[data-play]').forEach(b=>b.onclick=()=>startGame(b.dataset.play as WorldId));
  app.querySelectorAll<HTMLButtonElement>('[data-hero]').forEach(b=>b.onclick=()=>{heroWorld=b.dataset.hero as WorldId;renderMenu();app.querySelector<HTMLElement>(`[data-hero="${heroWorld}"]`)?.focus({preventScroll:true});});
  app.querySelectorAll<HTMLButtonElement>('[data-nav]').forEach(b=>b.onclick=()=>{collection=b.dataset.nav==='collection';renderMenu();if(collection)reveal('#worlds-title');else reveal('[data-nav="discover"]');});
  app.querySelector('.brand')?.addEventListener('click',e=>{e.preventDefault();collection=false;renderMenu();reveal('.brand');});
  app.querySelector('#hero-play')!.addEventListener('click',()=>startGame(heroWorld));
  app.querySelector('#explore')!.addEventListener('click',()=>reveal('#worlds-title'));
  app.querySelector('[data-action="settings"]')!.addEventListener('click',()=>openSettings());
  app.querySelector('#credits')!.addEventListener('click',()=>openAbout());
  app.querySelector('#save-game')!.addEventListener('click',()=>{save('44-saved',!saved);renderMenu();app.querySelector<HTMLElement>('#save-game')?.focus({preventScroll:true});toast(saved?'Saddlebound removed from your collection':'Saddlebound saved to your collection');});
  icons();
}
let gameScreen:HTMLElement|null=null;
let latestHud:HudState|null=null;
let locationTimer:ReturnType<typeof setTimeout>;
let gaitTimer:ReturnType<typeof setTimeout>;
const compassPips=new Map<string,HTMLElement>();
let releaseJoystick:(()=>void)|null=null;
let diagnostics=readStore('44-diagnostics',false);
let activeDialog:{el:HTMLElement; dismiss:()=>void}|null=null;
let previousFocus:HTMLElement|null=null;

async function startGame(id:WorldId){
  closeDialog(false);clearToast();
  resetRideCues();
  releaseJoystick?.();releaseJoystick=null;
  currentWorld=id;game?.dispose();game=null;
  save('44-played',true);
  document.body.classList.remove('hide-roam-hud');
  document.body.classList.add('playing');
  const s=stories[id];
  app.innerHTML=`<main class="game-screen roam">
    <div id="game-canvas" tabindex="-1" role="region" aria-label="Free roam: ${s.place}" inert></div>
    <div class="game-vignette"></div>
    <div class="roam-gesture" aria-hidden="true" inert>
      <span class="roam-gesture-hint">Drag to move</span>
      <div class="roam-stick"><span></span></div>
    </div>
    <header class="roam-header" aria-label="Free roam tools" inert>
      <div class="roam-compass roam-hud" role="img" aria-label="Compass: N">
        <div class="compass-track" aria-hidden="true">
          ${Array.from({length:32},(_,i)=>`<span class="compass-tick">${i%4===0?cardinals[i/4]:''}</span>`).join('')}
        </div>
      </div>
      <div class="roam-toolbar">
        <button class="roam-tool roam-hud" id="game-sound" title="World sounds" aria-label="World sounds" aria-pressed="${!settings.muted}">${icon(settings.muted?'volume-x':'volume-2')}</button>
        <button class="roam-tool" id="help-button" title="Controls" aria-label="Controls">${icon('circle-help')}</button>
        <button class="roam-tool" id="game-pause" title="Pause" aria-label="Pause">${icon('pause')}</button>
        <button class="roam-tool" id="toggle-hud" title="Hide HUD" aria-label="Hide HUD" aria-keyshortcuts="H">${icon('eye-off')}</button>
      </div>
    </header>
    <section class="roam-location roam-panel roam-hud roam-cue" aria-label="Location" aria-live="polite">
      <div class="roam-label" id="roam-location-label">${s.chip}</div>
      <h2 id="roam-location"></h2>
    </section>
    <div class="roam-status roam-panel roam-hud roam-cue" aria-label="Ride status">
      <div><strong id="gait">On foot</strong><span><strong id="speed">0</strong> km/h</span></div>
    </div>
    <p class="roam-diagnostics roam-panel roam-hud" id="roam-diagnostics" aria-label="Performance details" hidden></p>
    <p class="roam-onboarding roam-panel roam-hud" id="interaction" role="status"></p>
    <div class="roam-touch" role="group" aria-label="Touch controls" inert>
      <button data-touch="KeyQ"><span>Call horse</span></button><button data-touch="KeyE" hidden><span id="touch-interact">Mount</span></button>
      <button data-touch="Space" hidden><span>Jump</span></button><button data-touch="KeyV" aria-label="Camera distance"><span>View</span></button>
    </div>
    <div class="loading-screen" id="loading" role="status"><div class="overline">SADDLEBOUND</div><h2>Preparing ${s.place}…</h2><div class="loading-line"></div></div>
  </main>`;
  gameScreen=app.querySelector('.roam');
  updateOnboarding(false,false,false,0);
  icons();
  await new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r)));
  const surface=app.querySelector<HTMLElement>('#game-canvas')!;
  try {
    const {RidingGame}=await import('./game/engine');
    game=new RidingGame(surface,id,settings,updateHud,openPause,onGameMessage,openComplete);
    app.querySelector('#loading')?.remove();
    showLocation(s.place,s.chip);
  } catch(error){
    console.error(error);
    const loading=app.querySelector('#loading')!;
    loading.removeAttribute('role');
    loading.innerHTML=`<h2>This world couldn’t load.</h2><p>Enable browser graphics acceleration and try again.</p><button class="button primary" id="error-back">Back to the catalogue</button>`;
    loading.querySelector<HTMLButtonElement>('#error-back')!.onclick=returnToWorlds;
    loading.querySelector('button')?.focus();
    return;
  }

  for(const el of app.querySelectorAll<HTMLElement>('.roam [inert]'))el.inert=false;
  surface.focus({preventScroll:true});
  app.querySelector('#game-pause')!.addEventListener('click',openPause);
  app.querySelector('#help-button')!.addEventListener('click',()=>openControls());
  app.querySelector('#toggle-hud')!.addEventListener('click',toggleHud);
  app.querySelector('#game-sound')!.addEventListener('click',e=>{
    settings.muted=!settings.muted;
    save('44-settings',settings);game?.updateSettings(settings);updateSoundButton();
    if((e as MouseEvent).detail>0)surface.focus({preventScroll:true});
  });
  releaseJoystick=bindJoystick();
  bindTouchActions();
}
function onGameMessage(message:string){
  const discovery='Discovered · ';
  if(message.startsWith(discovery)){
    showLocation(message.slice(discovery.length),'Landmark discovered');
    return;
  }
  const roamMessages=[
    'Your companion is on the way.',
    'Your horse needs a clear path. Move into the open and call again.',
    'Come to a stop before dismounting.',
    'Find a little more room to dismount.',
    'Walk closer to your horse, or press Q to call it.',
    'The trail ends here. Turn back towards the wilds.',
    'Graphics context interrupted. Return to the menu to reload the world.'
  ];
  if(roamMessages.includes(message)){
    toast(touchInput.matches?message.replace('press Q','tap Call horse'):message);
  }
}
function openComplete(){}
function updateSoundButton(){
  const button=app.querySelector<HTMLButtonElement>('#game-sound');
  if(!button)return;
  button.setAttribute('aria-pressed',String(!settings.muted));
  button.innerHTML=icon(settings.muted?'volume-x':'volume-2');
  icons();
}
function toggleHud(){
  const focusWasInHud=document.activeElement instanceof HTMLElement&&document.activeElement.closest('.roam-hud');
  const hidden=document.body.classList.toggle('hide-roam-hud');
  const button=app.querySelector<HTMLButtonElement>('#toggle-hud');
  if(!button)return;
  if(hidden&&focusWasInHud)button.focus();
  button.title=hidden?'Show HUD':'Hide HUD';
  button.setAttribute('aria-label',button.title);
  button.innerHTML=icon(hidden?'eye':'eye-off');
  icons();
}
function pulseInput(code:string){
  game?.input(code,true);game?.input(code,false);
}
function bindTouchActions(){
  const deck=gameScreen!.querySelector<HTMLElement>('.roam-touch')!;
  let idle:ReturnType<typeof setTimeout>;
  const wake=()=>{
    deck.classList.remove('idle');
    clearTimeout(idle);
    idle=setTimeout(()=>deck.classList.add('idle'),2500);
  };
  wake();
  gameScreen!.addEventListener('pointerdown',wake,{passive:true});
  deck.addEventListener('focusin',wake);
  deck.querySelectorAll<HTMLButtonElement>('[data-touch]').forEach(b=>b.onclick=()=>pulseInput(b.dataset.touch!));
}
function bindJoystick(){
  const zone=gameScreen!.querySelector<HTMLElement>('.roam-gesture')!;
  const stick=zone.querySelector<HTMLElement>('.roam-stick')!;
  let pointer:number|null=null, x=0, y=0;
  let keys=new Set<string>();
  const steer=(dx:number,dy:number)=>{
    const distance=Math.hypot(dx,dy);
    const scale=distance>36?36/distance:1;
    stick.style.setProperty('--stick-x',`${dx*scale}px`);
    stick.style.setProperty('--stick-y',`${dy*scale}px`);
    const next=new Set<string>();
    if(Math.abs(dx)>Math.max(10,Math.abs(dy)*.55))next.add(dx>0?'KeyD':'KeyA');
    if(Math.abs(dy)>Math.max(10,Math.abs(dx)*.55))next.add(dy>0?'KeyS':'KeyW');
    if(Math.abs(dy)>=54&&(next.has('KeyW')||next.has('KeyS')))next.add('ShiftLeft');
    stick.classList.toggle('sprinting',next.has('ShiftLeft'));
    for(const code of keys)if(!next.has(code))game?.input(code,false);
    for(const code of next)if(!keys.has(code))game?.input(code,true);
    keys=next;
  };
  const stop=()=>{
    const id=pointer;pointer=null;
    steer(0,0);
    zone.classList.remove('active');
    if(id!==null&&zone.hasPointerCapture(id))zone.releasePointerCapture(id);
  };
  zone.onpointerdown=e=>{
    if(e.pointerType==='mouse'||pointer!==null)return;
    pointer=e.pointerId;x=e.clientX;y=e.clientY;
    const bounds=zone.getBoundingClientRect();
    stick.style.left=`${x-bounds.left}px`;stick.style.top=`${y-bounds.top}px`;
    zone.setPointerCapture(pointer);
    zone.classList.add('used','active');
  };
  zone.onpointermove=e=>{if(pointer===e.pointerId)steer(e.clientX-x,e.clientY-y);};
  zone.onpointerup=zone.onpointercancel=zone.onlostpointercapture=e=>{if(pointer===e.pointerId)stop();};
  return stop;
}
function setHudText(id:string,text:string){
  const el=gameScreen?.querySelector<HTMLElement>(`#${id}`);
  if(el&&el.textContent!==text)el.textContent=text;
}
function resetRideCues(){
  clearTimeout(locationTimer);clearTimeout(gaitTimer);
  latestHud=null;
  compassPips.clear();
}
function showLocation(name:string,label:string){
  const cue=gameScreen?.querySelector('.roam-location');
  if(!cue)return;
  setHudText('roam-location-label',label);
  setHudText('roam-location',name);
  cue.classList.add('visible');clearTimeout(locationTimer);
  locationTimer=setTimeout(()=>cue.classList.remove('visible'),3600);
}
function updateCompass(h:HudState){
  const compass=gameScreen?.querySelector('.roam-compass');
  const track=compass?.querySelector('.compass-track');
  if(!track)return;
  const bearingOffset=(bearing:number)=>((h.yaw-bearing+Math.PI)%turn+turn)%turn-Math.PI;
  const position=(mark:HTMLElement,bearing:number)=>{
    const offset=bearingOffset(bearing);
    mark.hidden=Math.abs(offset)>compassArc*(mark.textContent?.trim()?0.76:1);
    if(!mark.hidden)mark.style.left=`${50+offset/compassArc*50}%`;
  };
  track.querySelectorAll<HTMLElement>('.compass-tick').forEach((mark,i)=>position(mark,i*turn/32));
  const landmarks=h.landmarks??[];
  const labels=new Set(landmarks.map(l=>l.label));
  for(const [label,pip] of compassPips)if(!labels.has(label)){pip.remove();compassPips.delete(label);}
  for(const l of landmarks){
    let pip=compassPips.get(l.label);
    if(!pip){
      pip=document.createElement('span');pip.className='compass-pip';
      track.appendChild(pip);compassPips.set(l.label,pip);
    }
    pip.classList.toggle('discovered',l.discovered);
    const dx=l.x-h.x,dz=l.z-h.z;
    position(pip,Math.atan2(-dx,-dz));
    if(Math.hypot(dx,dz)<4)pip.hidden=true;
  }
  const heading=cardinals[((Math.round(h.yaw/turn*8)%8)+8)%8];
  compass?.setAttribute('aria-label',`Compass: ${heading}`);
}
function updateOnboarding(mounted:boolean,mounting:boolean,nearHorse:boolean,speed:number){
  const touch=touchInput.matches;
  const deck=gameScreen?.querySelector('.roam-touch');
  const show=(code:string,visible:boolean)=>{
    const button=deck?.querySelector<HTMLButtonElement>(`[data-touch="${code}"]`);
    if(button)button.hidden=!visible;
  };
  show('KeyQ',!mounted&&!mounting&&!nearHorse);
  show('KeyE',!mounting&&(mounted?speed<=1.8:nearHorse));
  show('Space',mounted&&!mounting);
  setHudText('touch-interact',mounted?'Dismount':'Mount');
  setHudText('interaction',mounting?(mounted?'Dismounting…':'Mounting…'):mounted?'':nearHorse
    ?touch?'Tap Mount to ride.':'Press E to mount.'
    :touch?'Walk to your horse or tap Call horse.':'Walk to your horse or press Q to call it.');
}
function rideGait(h:HudState){
  if(h.mounting)return h.mounted?'Dismounting':'Mounting';
  if(!h.mounted)return 'On foot';
  return gaitAt(h.speed).name;
}
function updateHud(h:HudState){
  const gait=rideGait(h);
  const status=gameScreen?.querySelector('.roam-status');
  if(!h.mounted||h.mounting)status?.classList.remove('visible');
  else if(status&&(!latestHud||gait!==rideGait(latestHud))){
    status.classList.add('visible');clearTimeout(gaitTimer);
    gaitTimer=setTimeout(()=>status.classList.remove('visible'),1900);
  }
  latestHud=h;
  setHudText('speed',String(Math.round(h.speed*3.6)));
  setHudText('gait',gait);
  updateCompass(h);
  updateOnboarding(h.mounted,h.mounting,h.nearHorse,h.speed);
  const performance=[typeof h.fps==='number'?`${Math.round(h.fps)} FPS`:'',h.renderer].filter(Boolean).join(' · ');
  showHudLine('roam-diagnostics',diagnostics?performance:'');
}
function showHudLine(id:string,text:string){
  const el=gameScreen?.querySelector<HTMLElement>(`#${id}`);
  if(el)el.hidden=!text;
  setHudText(id,text);
}
function closeDialog(resume=true){
  if(!activeDialog)return;
  activeDialog.el.remove();activeDialog=null;app.inert=false;
  if(resume){game?.setPaused(false);previousFocus?.focus({preventScroll:true});}
  previousFocus=null;
}
function modal(content:string,onBack?:()=>void){
  if(activeDialog)activeDialog.el.remove();
  else {
    previousFocus=document.activeElement as HTMLElement;
    releaseJoystick?.();
    game?.setPaused(true);
    app.inert=true;
  }
  const el=document.createElement('div');
  const dismiss=onBack??(()=>closeDialog());
  el.className=game?'modal-backdrop ride-overlay':'modal-backdrop';
  el.innerHTML=`<section class="modal roam-dialog" role="dialog" aria-modal="true" aria-labelledby="dialog-title" tabindex="-1">
    <button class="modal-close icon-button" aria-label="${onBack?'Back':'Close dialog'}">${icon(onBack?'arrow-left':'x')}</button>${content}
  </section>`;
  document.body.appendChild(el);
  activeDialog={el,dismiss};
  icons();
  el.querySelector<HTMLButtonElement>('.modal-close')!.onclick=dismiss;
  el.addEventListener('click',e=>{if(e.target===el)dismiss();});
  el.querySelector<HTMLElement>('[role="dialog"]')!.focus();
  return el;
}
document.addEventListener('keydown',e=>{
  if(activeDialog){
    e.stopPropagation();
    if(e.code==='Escape'){
      e.preventDefault();
      activeDialog.dismiss();
    }else if(e.code==='Tab'){
      const focusables=Array.from(activeDialog.el.querySelectorAll<HTMLElement>('button,input,select'));
      const edge=e.shiftKey?focusables[0]:focusables.at(-1);
      const active=document.activeElement;
      if(active===edge||!focusables.includes(active as HTMLElement)){
        e.preventDefault();
        (e.shiftKey?focusables.at(-1):focusables[0])?.focus();
      }
    }
    return;
  }
  if(!game)return;
  if(e.code==='KeyH'&&!e.repeat){
    e.preventDefault();
    e.stopPropagation();
    toggleHud();
  }else if(e.code==='Tab'||(['Space','Enter'].includes(e.code)&&e.target instanceof Element&&e.target.closest('button, summary'))){
    e.stopPropagation();
  }
});
function returnToWorlds(){
  closeDialog(false);
  collection=false;heroWorld=currentWorld;
  renderMenu();reveal('#worlds-title');
}
function openPause(){
  if(activeDialog)return;
  renderPause();
}
function renderPause(){
  const el=modal(`<div class="overline muted">SADDLEBOUND · EXPLORATION</div><h2 id="dialog-title">Ride paused</h2>
    <p id="pause-location"></p>
    <p id="pause-progress" hidden></p>
    <p id="pause-landmarks" hidden></p>
    <p id="pause-renderer" hidden></p>
    <div class="pause-buttons">
      <button class="button primary" id="resume">${icon('play')} Resume ride</button>
      <button class="button secondary" id="pause-settings">${icon('settings-2')} Settings</button>
      <button class="button secondary" id="pause-controls">${icon('circle-help')} Controls</button>
      <button class="button secondary" id="pause-worlds">${icon('arrow-left')} Choose a world</button>
    </div>`);
  const rideLine=(id:string,values:(string|undefined)[])=>{
    const line=el.querySelector<HTMLElement>(`#${id}`)!;
    line.textContent=values.filter(Boolean).join(' · ');line.hidden=!line.textContent;
  };
  rideLine('pause-location',[latestHud?.location||stories[currentWorld].place]);
  if(latestHud){
    const {distance,discovered,landmarks,renderer}=latestHud;
    rideLine('pause-progress',[`${Math.round(distance).toLocaleString()} m travelled`,discovered===undefined?undefined:`${discovered} ${discovered===1?'landmark':'landmarks'} discovered`]);
    rideLine('pause-landmarks',landmarks?.filter(l=>l.discovered).map(l=>l.label)??[]);
    if(renderer?.includes('Software rendering'))rideLine('pause-renderer',[renderer]);
  }
  el.querySelector('#resume')!.addEventListener('click',()=>closeDialog());
  el.querySelector('#pause-settings')!.addEventListener('click',()=>openSettings(renderPause));
  el.querySelector('#pause-controls')!.addEventListener('click',()=>openControls(renderPause));
  el.querySelector('#pause-worlds')!.addEventListener('click',openWorldPicker);
}
function openWorldPicker(){
  const el=modal(`<div class="overline muted">SADDLEBOUND · FREE ROAM</div><h2 id="dialog-title">Choose a world</h2>
    <p>Leaving ends this ride. The next ride starts at its trailhead.</p>
    <div class="pause-buttons">
      ${worldIds.map(id=>`<button class="button secondary" data-switch-world="${id}">Ride the ${stories[id].chip.toLowerCase()}</button>`).join('')}
      <button class="text-button" id="return-menu">${icon('arrow-left')} Back to the catalogue</button>
    </div>`,renderPause);
  el.querySelectorAll<HTMLButtonElement>('[data-switch-world]').forEach(b=>b.onclick=()=>startGame(b.dataset.switchWorld as WorldId));
  el.querySelector('#return-menu')!.addEventListener('click',returnToWorlds);
}
function openSettings(onBack?:()=>void){
  const el=modal(`<div class="overline muted">SADDLEBOUND · PREFERENCES</div><h2 id="dialog-title">Settings</h2>
    <label class="setting-row"><span>World sounds</span><input id="sound-setting" type="checkbox" ${!settings.muted?'checked':''}/></label>
    <label class="setting-row"><span>Visual quality<small>Try Performance for a smoother ride. Some changes apply on the next ride.</small></span><select id="quality-setting"><option value="high" ${settings.quality==='high'?'selected':''}>High</option><option value="low" ${settings.quality==='low'?'selected':''}>Performance</option></select></label>
    <label class="setting-row"><span>Camera sensitivity</span><input type="range" id="sensitivity-setting" min="0.4" max="2" step="0.1" value="${settings.sensitivity}"/></label>
    <label class="setting-row"><span>Performance readout<small>Show FPS and the renderer when available.</small></span><input id="diagnostics-setting" type="checkbox" ${diagnostics?'checked':''}/></label>
    <button class="button primary full" id="save-settings">Save settings ${icon('check')}</button>`,onBack);
  el.querySelector('#save-settings')!.addEventListener('click',()=>{
    settings={muted:!el.querySelector<HTMLInputElement>('#sound-setting')!.checked,quality:el.querySelector<HTMLSelectElement>('#quality-setting')!.value as GameSettings['quality'],sensitivity:Number(el.querySelector<HTMLInputElement>('#sensitivity-setting')!.value)};
    diagnostics=el.querySelector<HTMLInputElement>('#diagnostics-setting')!.checked;
    save('44-settings',settings);save('44-diagnostics',diagnostics);
    game?.updateSettings(settings);updateSoundButton();
    if(!diagnostics)showHudLine('roam-diagnostics','');
    if(onBack)onBack();else closeDialog();
    toast('Settings saved');
  });
}
function openControls(onBack?:()=>void){
  const controls=touchInput.matches
    ?[['Drag on the left','Move and steer'],['Push farther','Sprint'],['Jump','Jump while mounted'],['Mount / Dismount','Interact with your horse'],['Call horse','Bring your horse closer'],['Drag on the right','Orbit the camera'],['View','Switch the camera distance'],['Eye button','Hide or show the HUD']]
    :[['W A S D','Move and steer'],['Shift','Hold to sprint'],['Space','Jump'],['E','Interact / mount / dismount'],['Q','Call your horse'],['Drag / scroll wheel','Orbit / zoom the camera'],['C','Reset the camera'],['V','Switch the camera distance'],['H','Hide or show the HUD'],['Esc','Pause or resume']];
  const el=modal(`<div class="overline muted">SADDLEBOUND · FREE ROAM</div><h2 id="dialog-title">${touchInput.matches?'Touch controls':'Keyboard & mouse controls'}</h2>
    <div class="control-table">${controls.map(([key,desc])=>`<div><kbd>${key}</kbd><span>${desc}</span></div>`).join('')}</div>
    <p>Diamonds on the compass mark landmarks. Discovered landmarks are filled in.</p>
    ${touchInput.matches?'<button class="button secondary full" id="reset-view">Reset camera and resume</button>':''}`,onBack);
  el.querySelector('#reset-view')?.addEventListener('click',()=>{closeDialog();pulseInput('KeyC');});
}
function openAbout(){
  modal(`<div class="overline muted">A SMALL ESCAPE, MADE WITH CARE</div><h2 id="dialog-title">Welcome to 44games.</h2><p>A home for browser-playable worlds. Saddlebound is our first: a stylized, procedural horseback adventure with two worlds to ride.</p><p class="modal-note">Character concept artwork supplied by the creator: outlaw reference by Alex Negrea; knight reference from Heroes of the Borderlands. Landscape photography from Unsplash.</p>`);
}
const status=document.createElement('div');
status.id='toast';
status.setAttribute('role','status');
document.body.appendChild(status);
renderMenu();
