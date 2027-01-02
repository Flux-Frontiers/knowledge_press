import {finish} from '../clouds/preparation.js';
import {earth,optics,solarBeam,ozoneDensity,aerosolPhase} from './optics.js';
export {earth};

// Transmittance and higher orders shared by the ground bake and the
// altitude-dependent integrator. Unit incident solar irradiance.
export const airTables=Object.freeze({beam:[256,64],bounce:[32,32]});
const {radius,top,rayleigh,ozone,scatteringAlbedo}=earth;
const reach=Math.sqrt(top*(2*radius+top));
const clamp=x=>Math.max(0,Math.min(1,x));

function medium(z,out,profile){
  const m=Math.exp(-z/8),a=Math.exp(-z/1.2),o=ozoneDensity(z);
  for(let k=0;k<3;k++){
    const dust=a*profile.extinction[k];
    out[k]=m*rayleigh[k]+dust*scatteringAlbedo;
    out[k+3]=m*rayleigh[k]+dust+o*ozone[k];
  }
  return out;
}
const tangent=z=>-Math.sqrt(z*(2*radius+z))/(radius+z);
function toTop(z,mu){
  const r=radius+z,b=r*mu;
  return Math.sqrt(b*b+(top-z)*(2*radius+top+z))-b;
}
function toGround(z,mu){
  const r=radius+z,b=r*mu,k=b*b-z*(2*radius+z);
  return mu<0&&k>=0?z*(2*radius+z)/(-b+Math.sqrt(k)):-1;
}

// Sunlight from space to a height. Coordinates after Bruneton and Neyret
// give the horizon the resolution it needs.
function* bakeBeam(profile){
  const [w,h]=airTables.beam,data=new Float32Array(4*w*h);
  for(let y=0,i=0;y<h;y++){
    const rho=y/(h-1)*reach,z=Math.sqrt(radius*radius+rho*rho)-radius;
    const near=top-z,far=rho+reach;
    for(let x=0;x<w;x++,i+=4){
      if((x&31)===0)yield;
      const d=near+x/(w-1)*(far-near);
      const mu=d<=1e-6?1:((top-z)*(2*radius+top+z)-d*d)/(2*(radius+z)*d);
      // Rounding must not push the tangent ray into the planet.
      if(z>=top)data[i]=data[i+1]=data[i+2]=1;
      else solarBeam(z,Math.max(tangent(z)+1e-12,Math.min(1,mu)),48,data,i,profile);
      data[i+3]=1;
    }
  }
  return data;
}
export function readBeam(data,z,mu,out){
  const [w,h]=airTables.beam,edge=tangent(z);
  const open=clamp((mu-edge+.0046)/.0092);
  if(open<=0){out[0]=out[1]=out[2]=0;return out}
  const rho=Math.sqrt(z*(2*radius+z)),near=top-z;
  const x=clamp((toTop(z,Math.max(mu,edge))-near)/(rho+reach-near))*(w-1),y=clamp(rho/reach)*(h-1);
  const i=Math.min(w-2,Math.floor(x)),j=Math.min(h-2,Math.floor(y)),u=x-i,v=y-j,at=4*(i+w*j);
  const soft=open*open*(3-2*open);
  for(let k=0;k<3;k++){
    const a=data[at+k]*(1-u)+data[at+4+k]*u,b=data[at+4*w+k]*(1-u)+data[at+4*w+4+k]*u;
    out[k]=soft*(a*(1-v)+b*v);
  }
  return out;
}

// Four-point Gauss–Legendre on [0,1]. Split at the local tangent so
// the quadrature never interpolates through the limb of the planet.
// The other azimuthal half has exactly the same path lengths.
const nodes=[.0694318442,.3300094782,.6699905218,.9305681558];
const weights=[.1739274226,.3260725774,.3260725774,.1739274226];
const azimuths=Array.from({length:4},(_,i)=>Math.cos(Math.PI*(i+.5)/4));

// Path attenuation and the fraction scattered back from an isotropic
// source depend on height and direction, independent of solar position.
function bouncePath(z,mu,weight,profile,again){
  const hit=toGround(z,mu),span=hit>0?hit:toTop(z,mu);
  const steps=24,air=new Float64Array(6),through=[1,1,1],samples=[];
  for(let n=0;n<steps;n++){
    const dt=span*(2*n+1)/(steps*steps),t=span*(n/steps)**2+dt*.5;
    const r=Math.sqrt((radius+z)**2+t*t+2*(radius+z)*t*mu),height=Math.max(0,r-radius);
    medium(height,air,profile);
    const source=[0,0,0];
    for(let k=0;k<3;k++){
      const gone=-Math.expm1(-air[k+3]*dt),part=through[k]*air[k]*gone/air[k+3];
      again[k]+=weight*part;
      source[k]=weight*part/(4*Math.PI*azimuths.length);
      through[k]*=1-gone;
    }
    samples.push({height,t,r,source});
  }
  const ground=through.map(v=>v*weight*profile.groundAlbedo/(Math.PI*azimuths.length));
  return {mu,flat:Math.sqrt(1-mu*mu),samples,hit,ground};
}

// Light of all higher orders arriving from everywhere at a point. Each
// order is assumed isotropic, so the orders form a geometric series.
function* bakeBounce(beam,profile){
  const [w,h]=airTables.bounce,data=new Float32Array(4*w*h);
  const second=[0,0,0],again=[0,0,0],sun=[0,0,0];
  for(let y=0,i=0;y<h;y++){
    const z=.001+(top-.002)*(y/(h-1))**2,edge=tangent(z),r=radius+z;
    const paths=[];
    again.fill(0);
    for(const limit of [-1,1])for(let a=0;a<nodes.length;a++){
      const mu=edge+(limit-edge)*nodes[a],weight=.5*Math.abs(limit-edge)*weights[a];
      paths.push(bouncePath(z,mu,weight,profile,again));
    }
    for(let x=0;x<w;x++,i+=4){
      // Signed square concentrates samples on both sides of sunset.
      const u=2*x/(w-1)-1,s=u*Math.abs(u),side=Math.sqrt(Math.max(0,1-s*s));
      second.fill(0);
      for(const path of paths){
        yield;
        for(const az of azimuths){
          const cosine=path.mu*s+path.flat*side*az;
          for(const p of path.samples){
            readBeam(beam,p.height,(r*s+p.t*cosine)/p.r,sun);
            for(let k=0;k<3;k++)second[k]+=p.source[k]*sun[k];
          }
          if(path.hit>0){
            const mus=(r*s+path.hit*cosine)/radius;
            if(mus<=0)continue;
            readBeam(beam,0,mus,sun);
            for(let k=0;k<3;k++)second[k]+=path.ground[k]*sun[k]*mus;
          }
        }
      }
      for(let k=0;k<3;k++)data[i+k]=second[k]/(1-again[k]);
      data[i+3]=1;
    }
  }
  return data;
}
export function readBounce(data,z,s,out){
  const [w,h]=airTables.bounce,x=clamp(.5+.5*Math.sign(s)*Math.sqrt(Math.abs(s)))*(w-1),y=Math.sqrt(clamp(z/top))*(h-1);
  const i=Math.min(w-2,Math.floor(x)),j=Math.min(h-2,Math.floor(y)),u=x-i,v=y-j,at=4*(i+w*j);
  for(let k=0;k<3;k++){
    out[k]=(data[at+k]*(1-u)+data[at+4+k]*u)*(1-v)+(data[at+4*w+k]*(1-u)+data[at+4*w+4+k]*u)*v;
  }
  return out;
}

export const bakeAtmosphere=options=>finish(atmosphereRows(options));
export function* atmosphereRows(options){
  const profile=optics(options);
  const beam=yield* bakeBeam(profile);
  const bounce=yield* bakeBounce(beam,profile);
  return {beam,bounce,turbidity:profile.turbidity,groundAlbedo:profile.groundAlbedo};
}

/** Radiance of the clear sky on the CPU, for checks and for metering. view
 * and sun are sines of elevation, cosine is the angle between them. */
export function airRadiance(tables,height,view,sun,cosine,{steps=64,higher=true,distance=Infinity}={}){
  const profile=optics(tables);
  const z=Math.max(.0005,height),hit=toGround(z,view),end=hit>0?hit:toTop(z,view),span=Math.min(distance,end);
  const through=[1,1,1],out=[0,0,0],air=new Float64Array(6),beam=[0,0,0],bounce=[0,0,0];
  const ray=3*(1+cosine*cosine)/(16*Math.PI);
  const mie=aerosolPhase(cosine);
  for(let n=0;n<steps;n++){
    const dt=span*(2*n+1)/(steps*steps),t=span*(n/steps)**2+dt*.5;
    const r=Math.sqrt((radius+z)**2+t*t+2*(radius+z)*t*view),h=Math.max(0,r-radius),mu=((radius+z)*sun+t*cosine)/r;
    medium(h,air,profile);readBeam(tables.beam,h,mu,beam);readBounce(tables.bounce,h,mu,bounce);
    const dust=Math.exp(-h/1.2)*scatteringAlbedo;
    for(let k=0;k<3;k++){
      const gone=-Math.expm1(-air[k+3]*dt);
      const haze=dust*profile.extinction[k];
      const source=((air[k]-haze)*ray+haze*mie)*beam[k]+(higher?air[k]*bounce[k]:0);
      out[k]+=through[k]*source*gone/air[k+3];
      through[k]*=1-gone;
    }
  }
  if(hit>0&&span===hit){
    const mu=((radius+z)*sun+hit*cosine)/radius;
    readBeam(tables.beam,0,mu,beam);
    readBounce(tables.bounce,0,mu,bounce);
    for(let k=0;k<3;k++)out[k]+=through[k]*profile.groundAlbedo*(
      beam[k]*Math.max(0,mu)/Math.PI+(higher?bounce[k]:0));
  }
  return out;
}

// Both paths use the same scalar scene scale. Partial eye adaptation
// follows projected solar illuminance, with a soft horizon for diffuse
// light. No per-channel exposure and no highlight compression in the sky.
export function airExposure(tables,sun){
  const projected=.5*(sun+Math.sqrt(sun*sun+.0036));
  // A camera metered for a sunlit landscape needs about two more
  // stops as the direct beam disappears. Start at +5 degrees and
  // finish at -2 degrees. The moon and night floor are independent.
  const x=clamp((.08715574-sun)/(.08715574+.03489950));
  return 7.5*Math.min(16,(.75/projected)**.48)*(1+3*x*x*(3-2*x));
}
