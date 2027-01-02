import {finish} from '../clouds/preparation.js';
import {earth,optics,solarBeam,summer,ozoneDensity,aerosolPhase} from './optics.js';
import {atmosphereRows,readBeam,readBounce} from './atmosphere.js';
export {solarBeam};

const {radius,top,rayleigh,ozone,scatteringAlbedo}=earth;
const sq=x=>x*x;
const fit=x=>Math.max(0,Math.min(1,x));

// The directional light uses the same atmospheric column as the sky.
// Interpolate in sqrt(sine) to give grazing angles most of the resolution.
// The caller supplies its own exposure and weather-dependent direct energy.
const spectra=new WeakMap();
export function directTint(out,elevation,profile=summer){
  let direct=spectra.get(profile);
  if(!direct){
    direct=new Float32Array(2*41);
    for(let i=0;i<41;i++){
      const [r,g,b]=solarBeam(.42,sq(i/40),96,[0,0,0],0,profile);
      direct[i*2]=g/r;direct[i*2+1]=b/r;
    }
    spectra.set(profile,direct);
  }
  const u=Math.sqrt(fit(elevation))*40;
  const i=Math.min(39,Math.floor(u)),j=i*2,t=u-i;
  out.r=1;
  out.g=direct[j]*(1-t)+direct[j+2]*t;
  out.b=direct[j+1]*(1-t)+direct[j+3]*t;
  return out;
}

// Hold the view path fixed for all sun positions. The two coefficients
// already include extinction from the eye to the start of the interval
// and the integral through the interval. Each phase is applied only once.
function sightline(s,steps,profile){
  const rows=[],b=radius*s,distance=Math.sqrt(b*b+top*(2*radius+top))-b,through=[1,1,1];
  for(let i=0;i<steps;i++){
    const dt=distance*(2*i+1)/(steps*steps);
    const t=distance*sq(i/steps)+dt*.5;
    const r=Math.sqrt(radius*radius+t*(t+2*b)),height=r-radius;
    const m=Math.exp(-height/8),a=Math.exp(-height/1.2),o=ozoneDensity(height);
    const source=[];
    for(let k=0;k<3;k++){
      const scatter=m*rayleigh[k],dust=a*profile.extinction[k],loss=scatter+dust+o*ozone[k];
      const change=-Math.expm1(-dt*loss);
      const integral=through[k]*change/loss;
      source.push(scatter*integral,dust*scatteringAlbedo*integral);
      through[k]*=1-change;
    }
    rows.push({height,t,ratio:1/r,source});
  }
  return rows;
}

function radiance(rows,sun,cosine,profile,tables,exact,result,beam,bounce){
  const ray=3*(1+cosine*cosine)/(16*Math.PI);
  const mie=aerosolPhase(cosine);
  result.fill(0);
  for(const p of rows){
    const mu=(radius*sun+p.t*cosine)*p.ratio,s=p.source;
    if(exact)solarBeam(p.height,mu,128,beam,0,profile);
    else readBeam(tables.beam,p.height,mu,beam);
    // The Earth can hide the sun without hiding the illuminated upper air.
    if(tables)readBounce(tables.bounce,p.height,mu,bounce);
    for(let k=0;k<3;k++){
      const molecular=s[2*k],dust=s[2*k+1];
      result[k]+=beam[k]*(molecular*ray+dust*mie)+bounce[k]*(molecular+dust);
    }
  }
  return result;
}

const cosine=(v,s,azimuth)=>v*s+Math.sqrt(Math.max(0,(1-v*v)*(1-s*s)))*azimuth;
// Independent, dense solar quadrature. Supply tables to include the
// diffuse field, otherwise return just the first order for comparison.
export function skyRadiance(view,sun,azimuth,tables){
  const profile=tables?optics(tables):summer;
  return radiance(sightline(view,144,profile),sun,cosine(view,sun,azimuth),profile,tables,true,
    [0,0,0],[0,0,0],[0,0,0]);
}

// Layout: elevation, solar elevation, relative azimuth. Cube-root encoding
// preserves the faint afterglow in an eight-bit volume.
export const airSize=Object.freeze({view:40,sun:45,back:16,below:12,range:.5});
// Dense at the horizon, but also meet the zenith with a zero derivative.
// A plain square left the last 18 degrees in one cell. The negative
// extension now reaches nautical twilight instead of freezing at -8°.
export const elevationSine=u=>u*Math.abs(u)/(u*u+sq(1-Math.abs(u)));
function coordinate(s){
  const a=Math.sqrt(fit(Math.abs(s)));
  return Math.sign(s)*a/(a+Math.sqrt(fit(1-Math.abs(s))));
}
export const bakeDaylight=options=>finish(daylightRows(options));
export function* daylightRows(options){
  const tables=yield* atmosphereRows(options),profile=optics(tables);
  const {view,sun,back,below,range}=airSize;
  const bytes=new Uint8Array(view*sun*back*4),col=[0,0,0],beam=[0,0,0],bounce=[0,0,0];
  for(let x=0;x<view;x++){
    const v=elevationSine(x/(view-1)),rows=sightline(v,40,profile);
    for(let y=0;y<sun;y++){
      yield;
      const s=elevationSine((y-below)/(sun-below-1));
      for(let z=0;z<back;z++){
        const c=1-2*sq(z/(back-1)),at=4*(x+view*(y+sun*z));
        radiance(rows,s,cosine(v,s,c),profile,tables,false,col,beam,bounce);
        for(let k=0;k<3;k++)bytes[at+k]=Math.round(255*Math.cbrt(fit(col[k]/range)));
        bytes[at+3]=255;
      }
    }
  }
  return bytes;
}

// Mirror the trilinear RGBA8 sampler in clearAir for diffuse metering
// and numerical checks. Interpolate the encoded bytes before decoding.
export function daylightAt(bytes,v,s,azimuth,out=[0,0,0]){
  const {view,sun,back,below,range}=airSize;
  const x=(view-1)*coordinate(fit(v));
  const y=Math.max(0,Math.min(sun-1,below+(sun-below-1)*coordinate(s)));
  const z=(back-1)*Math.sqrt(fit(.5-.5*azimuth));
  const i=Math.min(view-2,Math.floor(x)),j=Math.min(sun-2,Math.floor(y)),k=Math.min(back-2,Math.floor(z));
  const u=x-i,w=y-j,t=z-k,at=4*(i+view*(j+sun*k)),row=4*view,plane=row*sun;
  for(let n=0;n<3;n++){
    const a=at+n,b=a+plane;
    const c=((1-u)*bytes[a]+u*bytes[a+4])*(1-w)+((1-u)*bytes[a+row]+u*bytes[a+row+4])*w;
    const d=((1-u)*bytes[b]+u*bytes[b+4])*(1-w)+((1-u)*bytes[b+row]+u*bytes[b+row+4])*w;
    out[n]=range*(((1-t)*c+t*d)/255)**3;
  }
  return out;
}
