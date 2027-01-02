// Kilometres, unit incident solar irradiance. Samples at 630, 550 and
// 440 nm. Rayleigh varies as lambda^-4. The ozone tent integrates to
// 15 km at peak density, 300 DU total (see docs/research.md).
export const earth=Object.freeze({
  radius:6360,top:100,rayleigh:[.007875,.013558,.03310],
  ozone:[.001728,.001881,.000085],g:.67,scatteringAlbedo:.9
});
const {radius,top,rayleigh,ozone}=earth,outer=radius+top;

// Preetham et al. (1999), appendix 1. Angstrom optical depth at each
// wavelength (micrometres), divided by the aerosol scale height in km.
export function optics({turbidity=3,groundAlbedo=.2}={}){
  if(!Number.isFinite(turbidity)||turbidity<1||turbidity>10){
    throw new RangeError('Expected turbidity from 1 to 10');
  }
  if(!Number.isFinite(groundAlbedo)||groundAlbedo<0||groundAlbedo>1){
    throw new RangeError('Expected groundAlbedo from 0 to 1');
  }
  const beta=.04608*turbidity-.04586;
  const extinction=[.63,.55,.44].map(w=>beta*w**-1.3/1.2);
  return {turbidity,groundAlbedo,extinction};
}
export const summer=optics();

// Unit-integral Henyey–Greenstein phase. Its mean cosine is exactly g,
// so we can use the measured aerosol asymmetry directly.
export function aerosolPhase(cosine){
  const g=earth.g;
  return (1-g*g)/(4*Math.PI*(1+g*g-2*g*cosine)**1.5);
}

const sq=x=>x*x;
export const ozoneDensity=z=>Math.max(0,1-Math.abs(z-25)/15);
function path(r,mu){
  const k=outer*outer-r*r;
  const b=r*mu;
  return Math.sqrt(b*b+k)-b;
}
function altitude(r,s,t){
  return Math.sqrt(r*r+t*(t+2*r*s))-radius;
}
function tangent(r){return Math.sqrt(1-sq(radius/r))}

// Transmission of a parallel solar beam from space down to the sample.
// A ray below the local tangent is in the planet's shadow.
// The table builders write directly into the destination. A bake visits
// millions of altitude samples, so keep their three densities in registers.
export function solarBeam(height,mu,steps=64,out=[0,0,0],at=0,air=summer){
  // A second red sample can share the three integrated density columns.
  const gas=air.rayleigh??rayleigh,absorption=air.ozone??ozone;
  const r=radius+height;
  if(mu < -tangent(r)){
    for(let k=0;k<gas.length;k++)out[at+k]=0;
    return out;
  }
  const distance=path(r,mu),minimum=Math.max(0,-mu*r);
  let ray=0,haze=0,oz=0;
  // Spend samples where the density scale height is short. For a setting
  // sun the densest point can be in the middle rather than at an endpoint.
  for(let side=-1;side<=1;side+=2){
    const span=side<0?minimum:distance-minimum;
    if(span<=0)continue;
    const count=Math.ceil(steps*span/distance);
    for(let i=0;i<count;i++){
      const dt=span*(2*i+1)/(count*count);
      const t=minimum+side*(span*sq(i/count)+dt*.5);
      const z=altitude(r,mu,t);
      ray+=Math.exp(-z/8)*dt;
      haze+=Math.exp(-z/1.2)*dt;
      oz+=ozoneDensity(z)*dt;
    }
  }
  for(let k=0;k<gas.length;k++)out[at+k]=Math.exp(-ray*gas[k]-haze*air.extinction[k]-oz*absorption[k]);
  return out;
}
