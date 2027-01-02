import {fallTime,cloudTop} from './column.js';

export const middleLevel=scale=>1050*scale;
export const iceLevel=scale=>Math.max(9500,1550*scale+1800*(scale-1));

// Centres and inverse diameters are also passed to 32-bit shader uniforms.
const metric=n=>Number.isFinite(n)&&Number.isFinite(Math.fround(n));
const extent=(n,scale)=>metric(n)&&n>0&&Number.isFinite(Math.fround(scale/n));

// Full widths in metres across and along the system's bearing. Centres refer to
// the supply at cloud base at time zero. Moving the eye never moves a cell.
function ellipse(spec){
  if(spec===undefined)return null;
  const {x,z,width,depth}=spec??{};
  if(!metric(x)||!metric(z)||!extent(width,2)||!extent(depth,2)){
    throw new RangeError('Expected cloudscape x, z and positive width and depth');
  }
  return Object.freeze({x,z,across:2/width,along:2/depth});
}

export function prepareCloudscape(spec,flow){
  if(spec==null)return null;
  if(typeof spec!=='object'||Array.isArray(spec))throw new TypeError('Expected a cloudscape');
  const {bearing=0,spacing=320,verticalScale=1,development=.35,streets=.3,shelf=0,cirrus=.25,ripples=0,stratus=0,green=0}=spec;
  if(!extent(spacing,320))throw new RangeError('Expected positive cloud spacing in metres');
  // The clear-sky distance also scales with the field. 60 km fits
  // both the history and reflection half-float alpha channel.
  if(!Number.isFinite(verticalScale)||verticalScale<1||verticalScale>5){
    throw new RangeError('Expected a cloudscape verticalScale from 1 to 5');
  }
  const {middleHeight=middleLevel(verticalScale),cirrusHeight=iceLevel(verticalScale)}=spec;
  if(!metric(middleHeight)||!metric(cirrusHeight)||middleHeight<=cloudTop*verticalScale||
    cirrusHeight<=middleHeight||cirrusHeight>20000){
    throw new RangeError('Expected the middle layer above the bank and cirrus above it up to 20000 m');
  }
  const controls=[development,streets,shelf,cirrus,ripples,stratus,green];
  if(!Number.isFinite(bearing)||controls.some(v=>!Number.isFinite(v)||v<0||v>1)){
    throw new RangeError('Invalid cloudscape direction or layer weight');
  }
  const theta=(bearing%360)*Math.PI/180;
  return Object.freeze({
    originX:flow.x,originZ:flow.z,axisX:Math.cos(theta),axisZ:Math.sin(theta),
    spacing,verticalScale,middleHeight,cirrusHeight,development,streets,shelf,cirrus,ripples,stratus,green,
    shower:ellipse(spec.shower),opening:ellipse(spec.opening)
  });
}

// Same footprint and fall drift as the shader. Smooth the boundary so
// crossing it cannot switch particles, glass or sound on in a single frame.
export function showerRate(s,x,z){
  const c=s.cloudscape,cell=c.shower;
  const dx=x+(s.flow.x-c.originX)-cell.x-s.windX*fallTime;
  const dz=z+(s.flow.z-c.originZ)-cell.z-s.windZ*fallTime;
  const a=(dx*c.axisX+dz*c.axisZ)*cell.across;
  const b=(dx*c.axisZ-dz*c.axisX)*cell.along;
  const t=Math.max(0,Math.min(1,(1-a*a-b*b)/.84));
  return t*t*(3-2*t);
}
