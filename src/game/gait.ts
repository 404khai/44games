import { clamp } from './rules';

export const GAITS = [
  { minimum: .25, name: 'Walking', stride: 2.2, minRate: .9, maxRate: 1.7, beats: [0,.25,.5,.75] },
  { minimum: 5, name: 'Trotting', stride: 3.6, minRate: 1.3, maxRate: 2.2, beats: [0,.5] },
  { minimum: 9, name: 'Cantering', stride: 5.5, minRate: 1.4, maxRate: 2.3, beats: [0,.19,.39] },
  { minimum: 14, name: 'Galloping', stride: 7, minRate: 1.7, maxRate: 2.7, beats: [0,.13,.29,.43] },
] as const;

export function gaitAt(speed:number) {
  let index=GAITS.length-1;
  while(index>=0&&Math.abs(speed)<GAITS[index].minimum)index--;
  if(index<0)return {index,rate:0,beats:[] as readonly number[],name:'In the saddle'};
  const gait=GAITS[index];
  return {index,rate:clamp(Math.abs(speed)/gait.stride,gait.minRate,gait.maxRate),beats:gait.beats,name:gait.name};
}

/** Unwrapped cycle events, including every beat crossed by a slow frame. */
export function beatsBetween(start:number,end:number,beats:readonly number[]) {
  const events:{phase:number;beat:number}[]=[];
  for(let cycle=Math.floor(start);cycle<=Math.floor(end);cycle++) {
    beats.forEach((beat,index)=>{const phase=cycle+beat;if(phase>=start&&phase<end)events.push({phase,beat:index});});
  }
  return events;
}
