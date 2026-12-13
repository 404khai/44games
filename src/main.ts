import './style.css';
import { createIcons, ArrowUpRight, ArrowRight, ArrowLeft, Volume2, VolumeX, Settings2, X, Compass, Wind, Play, Check, Pause, CircleHelp, Mountain, Sun, Bookmark, Eye, EyeOff } from 'lucide';
import type { RidingGame, GameSettings, HudState } from './game/engine';
import type { WorldId } from './game/types';

const app = document.querySelector<HTMLDivElement>('#app')!;
const icon = (name:string, cls='') => `<i data-lucide="${name}" class="${cls}"></i>`;
const icons = () => createIcons({icons:{ArrowUpRight,ArrowRight,ArrowLeft,Volume2,VolumeX,Settings2,X,Compass,Wind,Play,Check,Pause,CircleHelp,Mountain,Sun,Bookmark,Eye,EyeOff}});
function readStore<T>(key:string,fallback:T):T {try{return JSON.parse(localStorage.getItem(key)||'null')??fallback;}catch{return fallback;}}
function save(key:string,value:unknown){try{localStorage.setItem(key,JSON.stringify(value));}catch{/* Private browser storage is optional. */}}
let settings:GameSettings = {...{muted:false,quality:'high',sensitivity:1},...readStore<Partial<GameSettings>>('44-settings',{})};
let game:RidingGame|null=null, currentWorld:WorldId='outlaw', heroWorld:WorldId='outlaw', collection=false;
const touchInput = matchMedia('(pointer: coarse), (hover: none)');
const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)');
const worldIds:WorldId[] = ['outlaw','knight'];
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
type RoamHudState = Omit<HudState,'location'|'discovered'|'landmarks'> & {
  location?: unknown;
  discovered?: unknown;
  fps?: number;
  renderer?: string;
  landmarks?: readonly unknown[];
};

let gameScreen:HTMLElement|null=null;
let diagnostics=readStore('44-diagnostics',false);
let activeDialog:{el:HTMLElement; dismiss:()=>void}|null=null;
let previousFocus:HTMLElement|null=null;

async function startGame(id:WorldId){
  closeDialog(false);clearToast();
  currentWorld=id;game?.dispose();game=null;
  save('44-played',true);
  document.body.classList.remove('hide-roam-hud');
  document.body.classList.add('playing');
  const s=stories[id];
  app.innerHTML=`<main class="game-screen roam">
    <div id="game-canvas" tabindex="-1" role="region" aria-label="Free roam: ${s.place}" inert></div>
    <div class="game-vignette"></div>
    <header class="roam-header" aria-label="Free roam tools" inert>
      <div class="roam-compass roam-hud" aria-label="Compass">${icon('compass')} <strong id="heading">N</strong></div>
      <div class="roam-toolbar">
        <button class="roam-tool roam-hud" id="game-sound" aria-label="World sounds" aria-pressed="${!settings.muted}">${icon(settings.muted?'volume-x':'volume-2')}</button>
        <button class="roam-tool roam-hud" id="help-button" aria-label="Controls">${icon('circle-help')}<span>Controls</span></button>
        <button class="roam-tool roam-hud" id="game-pause" aria-label="Pause">${icon('pause')}<span>Pause</span></button>
        <button class="roam-tool roam-hud-toggle" id="toggle-hud" aria-label="Hide HUD" aria-keyshortcuts="H">${icon('eye-off')}</button>
      </div>
    </header>
    <section class="roam-location roam-panel roam-hud" aria-label="Location">
      <div class="roam-label">FREE ROAM · ${s.chip}</div>
      <h2 id="roam-location">${s.place}</h2>
      <p id="roam-discovered" hidden></p>
      <details id="roam-landmark-panel" hidden><summary>Landmarks</summary><p id="roam-landmarks"></p></details>
      <p id="roam-diagnostics" aria-label="Performance details" hidden></p>
    </section>
    <div class="roam-status roam-panel roam-hud" aria-label="Ride status">
      <div><strong id="gait">On foot</strong><span><strong id="speed">0</strong> km/h</span></div>
      <p id="travel-distance">0 m travelled</p>
    </div>
    <p class="roam-onboarding roam-panel roam-hud" id="interaction" role="status"></p>
    <div class="roam-keyboard roam-panel roam-hud" aria-label="Keyboard shortcuts">
      <span><kbd>W A S D</kbd> Move</span><span><kbd>Shift</kbd> Sprint</span><span><kbd>Space</kbd> Jump</span><span><kbd>E</kbd> Interact</span>
    </div>
    <div class="roam-touch roam-hud" role="group" aria-label="Touch controls" inert>
      <div class="roam-dpad">
        <button data-touch="KeyW" aria-label="Forward">↑</button><button data-touch="KeyA" aria-label="Turn left">←</button>
        <button data-touch="KeyS" aria-label="Backward">↓</button><button data-touch="KeyD" aria-label="Turn right">→</button>
      </div>
      <div class="roam-touch-actions">
        <button data-touch="KeyQ">Call horse</button><button data-touch="KeyE" id="touch-interact">Mount</button>
        <button data-touch="ShiftLeft">Sprint</button><button data-touch="Space">Jump</button>
        <button data-touch="KeyC">Reset view</button><button data-touch="KeyV">Camera distance</button>
      </div>
    </div>
    <div class="loading-screen" id="loading" role="status"><div class="overline">SADDLEBOUND</div><h2>Preparing ${s.place}…</h2><div class="loading-line"></div></div>
  </main>`;
  gameScreen=app.querySelector('.roam');
  updateOnboarding(false,false,false);
  icons();
  await new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r)));
  const surface=app.querySelector<HTMLElement>('#game-canvas')!;
  try {
    const {RidingGame}=await import('./game/engine');
    game=new RidingGame(surface,id,settings,updateHud,openPause,onGameMessage,openComplete);
    app.querySelector('#loading')?.remove();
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
  app.querySelectorAll<HTMLButtonElement>('[data-touch]').forEach(bindTouchButton);
}
function onGameMessage(message:string){
  toast(message);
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
  button.setAttribute('aria-label',hidden?'Show HUD':'Hide HUD');
  button.innerHTML=hidden?`${icon('eye')} <span>Show HUD</span>`:icon('eye-off');
  icons();
}
function bindTouchButton(button:HTMLButtonElement){
  const code=button.dataset.touch!;
  const held=new Set<number>();
  const press=(id:number)=>{
    if(!held.size)game?.input(code,true);
    held.add(id);
  };
  const release=(id:number)=>{
    if(held.delete(id)&&!held.size)game?.input(code,false);
  };
  button.onpointerdown=e=>{
    if(e.button!==0)return;
    e.preventDefault();
    button.setPointerCapture(e.pointerId);
    press(e.pointerId);
  };
  button.onpointerup=button.onpointercancel=button.onlostpointercapture=e=>release(e.pointerId);
  button.onkeydown=e=>{
    if(e.code==='Space'||e.code==='Enter'){
      e.preventDefault();
      if(!e.repeat)press(-1);
    }
  };
  button.onkeyup=e=>{
    if(e.code==='Space'||e.code==='Enter')release(-1);
  };
  button.onblur=()=>release(-1);
  button.onclick=e=>{
    if(e.detail!==0)return;
    press(-1);release(-1);
  };
}
function setHudText(id:string,text:string){
  const el=gameScreen?.querySelector<HTMLElement>(`#${id}`);
  if(el&&el.textContent!==text)el.textContent=text;
}
function updateOnboarding(mounted:boolean,mounting:boolean,nearHorse:boolean,canDismount=true){
  const touch=touchInput.matches;
  setHudText('touch-interact',mounted?'Dismount':'Mount');
  setHudText('interaction',mounting?(mounted?'Dismounting…':'Mounting…'):mounted?(canDismount?(touch?'Tap Dismount to get down.':'Press E to dismount.'):'Come to a stop to dismount.'):nearHorse
    ?touch?'Tap Mount to ride.':'Press E to mount.'
    :touch?'Walk to your horse and tap Mount.':'Walk to your horse and press E to mount.');
}
function placeName(value:unknown):string{
  if(typeof value==='string')return value;
  if(value&&typeof value==='object'){
    if('name' in value&&typeof value.name==='string')return value.name;
    if('label' in value&&typeof value.label==='string')return value.label;
  }
  return '';
}
function updateHud(h:RoamHudState){
  setHudText('speed',String(Math.round(h.speed*3.6)));
  setHudText('gait',h.mounting?(h.mounted?'Dismounting':'Mounting'):!h.mounted?'On foot':h.speed>=14?'Galloping':h.speed>=9?'Cantering':h.speed>=5?'Trotting':h.speed>.25?'Walking':'In the saddle');
  setHudText('travel-distance',`${Math.round(h.distance).toLocaleString()} m travelled`);
  setHudText('heading',['N','NW','W','SW','S','SE','E','NE'][Math.round(((h.yaw%(Math.PI*2)+Math.PI*2)%(Math.PI*2))/(Math.PI/4))%8]);
  updateOnboarding(h.mounted,h.mounting,h.nearHorse,h.speed<=1.8);
  setHudText('roam-location',placeName(h.location)||stories[currentWorld].place);
  const count=typeof h.discovered==='number'?h.discovered:Array.isArray(h.discovered)?h.discovered.length:h.discovered instanceof Set?h.discovered.size:null;
  showHudLine('roam-discovered',count===null?placeName(h.discovered):`${count} ${count===1?'landmark':'landmarks'} discovered`);
  const landmarks=h.landmarks?.map(placeName).filter(Boolean).join(' · ')??'';
  const panel=gameScreen?.querySelector<HTMLElement>('#roam-landmark-panel');
  if(panel)panel.hidden=!landmarks;
  setHudText('roam-landmarks',landmarks);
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
    game?.setPaused(true);
    app.inert=true;
  }
  const el=document.createElement('div');
  const dismiss=onBack??(()=>closeDialog());
  el.className='modal-backdrop';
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
  const el=modal(`<div class="overline muted">SADDLEBOUND · FREE ROAM</div><h2 id="dialog-title">Ride paused</h2>
    <p>Exploring ${stories[currentWorld].place}.</p>
    <div class="pause-buttons">
      <button class="button primary" id="resume">${icon('play')} Resume ride</button>
      <button class="button secondary" id="pause-settings">${icon('settings-2')} Settings</button>
      <button class="button secondary" id="pause-controls">${icon('circle-help')} Controls</button>
      <button class="button secondary" id="pause-worlds">${icon('arrow-left')} Choose a world</button>
    </div>`);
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
    ?[['Arrow buttons','Move and steer'],['Sprint','Hold while moving'],['Jump','Jump'],['Mount / Dismount','Interact with your horse'],['Call horse','Bring your horse closer'],['Drag the scene','Orbit the camera'],['Reset view','Reset the camera'],['Camera distance','Switch the camera distance'],['Eye button','Hide or show the HUD']]
    :[['W A S D','Move and steer'],['Shift','Hold to sprint'],['Space','Jump'],['E','Interact / mount / dismount'],['Q','Call your horse'],['Drag / scroll wheel','Orbit / zoom the camera'],['C','Reset the camera'],['V','Switch the camera distance'],['H','Hide or show the HUD'],['Esc','Pause or resume']];
  modal(`<div class="overline muted">SADDLEBOUND · FREE ROAM</div><h2 id="dialog-title">${touchInput.matches?'Touch controls':'Keyboard & mouse controls'}</h2>
    <div class="control-table">${controls.map(([key,desc])=>`<div><kbd>${key}</kbd><span>${desc}</span></div>`).join('')}</div>`,onBack);
}
function openAbout(){
  modal(`<div class="overline muted">A SMALL ESCAPE, MADE WITH CARE</div><h2 id="dialog-title">Welcome to 44games.</h2><p>A home for browser-playable worlds. Saddlebound is our first: a stylized, procedural horseback adventure with two worlds to ride.</p><p class="modal-note">Character concept artwork supplied by the creator: outlaw reference by Alex Negrea; knight reference from Heroes of the Borderlands. Landscape photography from Unsplash.</p>`);
}
const status=document.createElement('div');
status.id='toast';
status.setAttribute('role','status');
document.body.appendChild(status);
renderMenu();
