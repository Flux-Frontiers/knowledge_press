import {cloudBase,cloudTop} from '../weather/column.js';
import {middleLevel,iceLevel} from '../weather/cloudscape.js';
import {airExposure} from '../weather/atmosphere.js';
import {daylightAt} from '../weather/solar-air.js';
import {earth,optics,solarBeam} from '../weather/optics.js';

export const solarRadius=.0061,discLimit=21;
// The last scattering order sets the thick-column limit of the bank.
export const bankShadow=Object.freeze({stop:126,extinction:.060,broad:.098});
export const nightHorizon=[.009,.015,.037],nightZenith=[.003,.0075,.026];
const solidAngle=Math.PI*solarRadius*solarRadius;
const nightExposure=airExposure(null,-.19); // full night in illuminate()

// Fraction of the solar disc above the local tangent. For a partially
// visible disc, sample the beam at the centroid of its exposed segment.
// The linear HDR core keeps its existing peak, but only while the direct
// irradiance divided by the disc's solid angle can actually supply it.
function discLight(height,s,gain,profile,tmp){
  if(s>.15)return 1; // Even T=10 at sea level reaches the limit here.
  const z=Math.min(earth.top,Math.max(0,height*.001));
  const dip=Math.sqrt(z*(2*earth.radius+z))/(earth.radius+z);
  const u=Math.min(1,(s+dip)/solarRadius);
  if(u<=-1)return 0;
  const chord=Math.sqrt(1-u*u),area=Math.acos(-u)+u*chord;
  const centre=s+2*solarRadius*chord**3/(3*area);
  solarBeam(z,centre,48,tmp,0,profile);
  return area/Math.PI*Math.min(1,gain*tmp[0]/(solidAngle*discLimit));
}

// At a distance the solar elevation changes with the local vertical.
// The matrices hold beam radiances to either side of the overhead ray
// and the vertical optical depth from the observer to the sheet.
export const sheetSpan=.012;
// The cloud opening has a finite angular correlation with the solar ray.
// A 0.75 degree core broadens in variance with slant scattering depth
// (fixed particle mix, 1.5 degrees per independent deflection).
const coreVariance=(.75*Math.PI/180)**2;
// Delta scaling (Joseph et al., 1976). A small forward deflection
// removes light from a pencil beam, but leaves it in an extended source.
// Only broad scattering orders and extended sheets use this extinction.
const transport=1-earth.scatteringAlbedo*earth.g**2;
// After removing the forward delta, g' = (g - g²)/(1 - g²).
// Keep the first two nonconstant Legendre terms of the broad lobe.
// Both have zero spherical mean. The DC term is already in the return.
const g=earth.g/(1+earth.g);
export const phaseLinear=3*g,phaseQuadratic=2.5*g*g;
function incident(out,z,s,gain,profile){
  solarBeam(z,s,48,out,0,profile);
  for(let k=0;k<3;k++)out[k]*=gain/(4*Math.PI);
}
function sheetSun(out,paths,z,s,gain,profile){
  incident(out,z,s,gain,profile);
  for(let side=0;side<2;side++){
    const at=3*side;
    // Smoothly drop the lateral correction when the sun is well up.
    if(s>-.13&&s<.25){
      const offset=sheetSpan*Math.min(1,(.25-s)*10);
      solarBeam(z,s+(side?offset:-offset),48,paths,at,profile);
      for(let k=0;k<3;k++)paths[at+k]*=gain/(4*Math.PI);
    }else paths.set(out,at);
  }
}

// Integral of the same triangular ozone profile used by solarBeam.
function ozoneColumn(z){
  return z<=25?Math.max(0,z-10)**2/30:15-Math.max(0,40-z)**2/30;
}
function eyePath(out,at,z,eye,profile,extended){
  const lo=Math.min(z,eye),span=Math.abs(eye-z);
  const molecules=-8*Math.exp(-lo/8)*Math.expm1(-span/8);
  const dust=-1.2*Math.exp(-lo/1.2)*Math.expm1(-span/1.2);
  const ozone=Math.abs(ozoneColumn(z)-ozoneColumn(eye));
  // Sheets store the vertical optical depth. The bank uses the mean
  // extinction per metre, including the limit of a horizontal segment.
  for(let k=0;k<3;k++){
    const gas=molecules*earth.rayleigh[k]+ozone*earth.ozone[k];
    if(extended)out[at+k]=gas+transport*dust*profile.extinction[k];
    else if(span>1e-6)out[at+k]=.001*(gas+dust*profile.extinction[k])/span;
    else out[at+k]=.001*(earth.rayleigh[k]*Math.exp(-z/8)+profile.extinction[k]*Math.exp(-z/1.2));
  }
}

// Average incident sky and reflected ground radiance. Equal cells in
// sin²(elevation) integrate the projected solid angle of the hemisphere.
// Exclude the disc. Its irradiance enters the phase function separately.
const rings=[Math.sqrt(1/6),Math.sqrt(.5),Math.sqrt(5/6)];
const azimuths=[.92387953,.38268343,-.38268343,-.92387953];

// Directional skylight is more wavelength-selective than the diffuse
// illuminance of the whole hemisphere. Use 680/550/440 nm here, while
// keeping the 630 nm sample for the shared sky and bank lighting. Both
// red bands use the same path integral. ASTM G173 extraterrestrial flux
// in 10 nm bins, relative to the 360–840 nm mean (Bruneton, 2017).
const incidentSpectrum=[1.474,1.8504,1.91198].map(v=>v/1.553);
const bands=[3,1,2];
const rayleigh=[...earth.rayleigh,earth.rayleigh[0]*(630/680)**4];
const ozone=[...earth.ozone,.000650]; // 680 nm, 300 DU
// Escape probability of an isotropic order at the midpoint of the
// molecular column. Integrate over direction cosine, not projected area.
// Only the extra cloud reflection is new to the clear multiple scattering.
function upperColumn(out,scale){
  out.fraction=Math.exp(-cloudTop*.001*scale/8);
  for(let k=0;k<3;k++){
    const tau=8*out.fraction*rayleigh[bands[k]];
    const pass=mu=>Math.exp(-.5*tau/mu);
    out.escape[k]=.17392742*(pass(.06943184)+pass(.93056816))
      +.32607258*(pass(.33000948)+pass(.66999052));
    out.back[k]=.5*(1-Math.exp(-2*tau));
  }
}

// Columns of the lower-air shadow model. Sample the overlying molecular
// atmosphere in intervals of equal Rayleigh mass. The first moment gives
// a mean extinction to those sources. The sun ray includes ozone.
const samples=Array.from({length:12},(_,i)=>{
  const fraction=(i+.5)/12,z=-8*Math.log(1-fraction);
  return {z,molecules:8*fraction,dust:1.2*(1-Math.exp(-z/1.2)),ozone:ozoneColumn(z)};
});
function molecularLight(out,s,gain,profile,tmp){
  out.fill(0);
  for(const {z,molecules,dust,ozone} of samples){
    solarBeam(z,s,32,tmp,0,profile);
    for(let k=0;k<4;k++){
      const r=profile.rayleigh[k],weight=r*tmp[k];
      out[k]+=weight;
      out[k+4]+=weight*(molecules*r+dust*profile.extinction[k]+ozone*profile.ozone[k]);
    }
  }
  for(let k=0;k<4;k++){
    out[k+4]/=out[k]||1;
    out[k]*=8/samples.length*gain*3/(16*Math.PI);
  }
}

function ramp(a,b,x){
  const u=Math.min(1,Math.max(0,(x-a)/(b-a)));
  return u*u*(3-2*u);
}

// Use 1-g per air mass as the amount of the broad peak left in
// the directional average. The narrow solar core has its own lobe.
const broadTransmission=Math.log(1-earth.g);
const openAir={escape:[],back:[]};
upperColumn(openAir,0);

const cloudFraction=control=>ramp(.06,.53,control);
const logTransmission=fraction=>Math.log(Math.max(.001,1-fraction));

// The first three screen components describe the directional sky.
// Only the last component measures shade beneath the local bank.
function skySources(light,s,bank,regional,field){
  const {profile,sky,clear,moments,upper,gas,surface}=field;
  const {diffuse,screen,column,crest,fairDay,returnDepth,aerosol}=light;
  // A thin deck leaves much of the lower aerosol exposed. Hand the
  // broad lobe to the deck as its cover reaches the forward fraction
  // removed by delta scaling. The two angular transmissions multiply.
  const fraction=cloudFraction(regional);
  const deck=ramp(0,1-transport,fraction),open=1-deck;
  const delta=deck*fraction*(.75-profile.groundAlbedo);
  const covered=1-fairDay;
  const localDust=1.2*(1-Math.exp(-bank/1.2));
  screen[1]=1/Math.max(.15,s);
  screen[2]=ramp(-.02,.04,s);
  screen[0]=logTransmission(fraction)+open*screen[2]*broadTransmission;
  const weight=screen[2]*(1-Math.exp(screen[0]*(screen[1]+1.5)));
  for(let k=0;k<3;k++){
    diffuse[k]=clear[k];
    if(!weight){
      column[k]=column[k+3]=column[k+6]=aerosol[k]=0;
      returnDepth[k]=8*earth.rayleigh[k];
      continue;
    }
    // The part of the ground behind the deck is replaced by a
    // Lambertian reflector at cloud top, with albedo 0.75.
    const reflected=delta*(.5*sky[k]+2*Math.max(s,0)*crest[k]);
    // Half of the light scattered in the upward molecular column
    // returns to the deck. Sum repeated returns on the added albedo.
    const back=.5*(1-Math.exp(-2*8*earth.rayleigh[k]));
    // Keep the Float32 rounding of the original shared shade field.
    const ambient=Math.fround(Math.max(0,clear[k]+reflected)/(1-delta*back));
    // The directional gap keeps its own source and extinction. Sum the
    // extra diffuse orders geometrically, then the deck/air returns.
    const i=bands[k],flux=incidentSpectrum[k];
    // The full path also crosses gas below the reflector. Only the mass
    // above it contributes to this extra source in the column average.
    const source=clear[k]*(deck+open/openAir.escape[k])+reflected*upper.fraction/upper.escape[k];
    const bounce=Math.max(0,source)/(1-delta*upper.back[k]);
    column[k]=covered*moments[k]+fairDay*flux*moments[i];
    column[k+3]=covered*moments[k+4]+fairDay*moments[i+4];
    // Integrate the diffuse source in the gas and the exposed aerosol.
    // Delta scaling removes the same forward fraction from scattering
    // and extinction. Absorption contributes only to the latter.
    const dust=open*1.2*(covered*profile.extinction[k]+fairDay*gas.extinction[i]);
    const depth=8*(covered*earth.rayleigh[k]+fairDay*rayleigh[i])+dust*transport;
    const albedo=1-dust*(1-earth.scatteringAlbedo)/depth;
    column[k+6]=(covered*ambient+fairDay*flux*bounce)*albedo;
    returnDepth[k]=depth;
    // Redistribute only the sunlit part of the aerosol source. Limit
    // it by the total diffuse return so the back sky stays positive.
    const beam=covered*surface[k]+fairDay*flux*surface[i];
    const scatter=dust*earth.scatteringAlbedo*(1-earth.g**2);
    aerosol[k]=Math.min(column[k+6],beam*scatter/depth);

    // Meter the same open-air spectrum for cloud light. Under a deck
    // the bank sees the hemispherical field above the lowest aerosol.
    const single=deck*moments[k]+open*column[k];
    const indirect=deck*ambient+open*column[k+6];
    const optical=deck*8*earth.rayleigh[k]+open*depth;
    const loss=Math.max(0,deck*moments[4+k]+open*column[k+3]-localDust*profile.extinction[k]);
    let sum=0;
    for(const v of rings){
      const path=1/Math.sqrt(v*v+.0025);
      const cos2=v*v*s*s+.5*(1-v*v)*(1-s*s); // azimuthal mean
      const phase=phaseLinear*v*s+phaseQuadratic*(3*cos2-1);
      const scattered=indirect+open*aerosol[k]*phase;
      sum+=single*(1+cos2)*path*Math.exp(-loss*path)+scattered*(1-Math.exp(-optical*path));
    }
    diffuse[k]+=weight*(sum/rings.length-clear[k]);
  }
}

export function skyLighting(fields){
  const profile=optics(fields);
  const extended={extinction:profile.extinction.map(v=>transport*v)};
  const gas={rayleigh,ozone,extinction:[...profile.extinction,profile.extinction[0]*(630/680)**1.3]};
  const upper={fraction:1,escape:[1,1,1],back:[0,0,0]};
  const moments=new Float32Array(8),returnDepth=earth.rayleigh.map(v=>8*v);
  const beam=[0,0,0],middle=[0,0,0],ice=[0,0,0],diffuse=[0,0,0],horizon=[0,0,0],sample=[0,0,0,0];
  const broad=[0,0,0],base=[0,0,0],crest=[0,0,0],midPaths=new Float32Array(9),icePaths=new Float32Array(9);
  const column=new Float32Array(9),eyeLoss=[0,0,0],screen=[0,0,0,0],sky=[0,0,0],clear=[0,0,0];
  const surface=[0,0,0,0],aerosol=[0,0,0];
  const field={profile,sky,clear,moments,upper,gas,surface};
  const result={
    fairDay:0,aureole:310,returnDepth,aerosol,column,eyeLoss,screen,beam,broad,base,crest,
    middle,ice,midPaths,icePaths,diffuse,horizon,gain:0,loss:0,disc:0,nightGain:0,sheetDepth:0
  };
  let elevation,scale,eye,hadMiddle,midHeight,highHeight,cover,region;
  return function lighting(s,layerScale,height,hasMiddle=false,sheets,cloud=0,wet=0,ambientCover=0){
    // Only overcast or precipitation replaces the regional illumination
    // with the local deck. In fair weather local water affects the march.
    const moisture=ramp(0,.15,wet);
    const closed=Math.max(ramp(.5,.64,cloud),moisture);
    const regional=closed===1?cloud:ambientCover+(cloud-ambientCover)*closed;
    const previousDay=result.fairDay;
    // As the openings close, light from the surrounding droplets takes over.
    result.fairDay=ramp(.12,.32,s)*(1-ramp(.4,.64,regional))*(1-moisture);
    // In the small-angle limit 2*(1-mu) is the angular distance squared.
    // Interpolate variance to keep the previous opening at low sun.
    const slant=earth.scatteringAlbedo*1.2*profile.extinction[1]/Math.max(.15,s);
    const variance=coreVariance*(1+4*slant);
    result.aureole=1/((1-result.fairDay)/310+.5*result.fairDay*variance);
    const mid=sheets?.x??middleLevel(layerScale),high=sheets?.y??iceLevel(layerScale);
    const bank=.55*layerScale,eyeKm=Math.max(0,height*.001);
    const changed=s!==elevation||scale!==layerScale,moved=eye!==height;
    if(s!==elevation)result.gain=airExposure(null,s);
    const gain=result.gain;
    if(s!==elevation||moved){
      result.disc=discLight(height,s,gain,profile,sample);
      // The diffuse light from distant sheets becomes visible in the
      // lower air as the observer moves into the planet's shadow.
      const dip=Math.sqrt(eyeKm*(2*earth.radius+eyeKm))/(earth.radius+eyeKm);
      const shadow=ramp(-solarRadius,solarRadius,-s-dip);
      result.sheetDepth=shadow*earth.scatteringAlbedo*profile.extinction[1]*1.2*Math.exp(-eyeKm/1.2);
    }
    if(scale!==layerScale)upperColumn(upper,layerScale);
    if(moved||scale!==layerScale){
      eyePath(eyeLoss,0,bank,eyeKm,profile,false);
      result.loss=eyeLoss[1];
      eye=height;
    }
    if(hasMiddle){
      if(s!==elevation||!hadMiddle||midHeight!==mid)sheetSun(middle,midPaths,mid*.001,s,gain,profile);
      if(moved||!hadMiddle||midHeight!==mid)eyePath(midPaths,6,mid*.001,eyeKm,profile,true);
    }else if(hadMiddle){
      middle.fill(0);
      midPaths.fill(0);
    }
    if(s!==elevation||highHeight!==high)sheetSun(ice,icePaths,high*.001,s,gain,profile);
    if(moved||highHeight!==high)eyePath(icePaths,6,high*.001,eyeKm,profile,true);
    hadMiddle=hasMiddle;midHeight=mid;highHeight=high;
    if(changed){
      incident(beam,bank,s,gain,profile);
      incident(broad,bank,s,gain,extended);
      incident(base,cloudBase*.001*layerScale,s,gain,profile);
      incident(crest,cloudTop*.001*layerScale,s,gain,profile);
      scale=layerScale;
    }
    if(s!==elevation){
      elevation=s;
      if(s>-.02)molecularLight(moments,s,gain,gas,sample);
      // Do not apply a fully dark-adapted floor to civil twilight.
      result.nightGain=Math.min(1,gain/nightExposure);
      daylightAt(fields.daylight,0,s,0,horizon);
      sky.fill(0);
      for(const v of rings)for(const az of azimuths){
        daylightAt(fields.daylight,v,s,az,sample);
        for(let k=0;k<3;k++)sky[k]+=sample[k];
      }
      solarBeam(0,s,48,sample,0,gas);
      for(let k=0;k<4;k++)surface[k]=sample[k]*gain/(4*Math.PI);
      for(let k=0;k<3;k++){
        sky[k]*=gain/(rings.length*azimuths.length);
        const ground=profile.groundAlbedo*(sky[k]+gain*sample[k]*Math.max(0,s)/Math.PI);
        clear[k]=.5*(sky[k]+ground);
        horizon[k]*=gain;
      }
    }
    if(changed||region!==regional||previousDay!==result.fairDay){
      region=regional;
      skySources(result,s,bank,regional,field);
    }
    if(changed||cover!==cloud){
      cover=cloud;
      const local=logTransmission(cloudFraction(cloud));
      screen[3]=screen[2]*(1-Math.exp(local*(screen[1]+1.5)));
    }
    return result;
  };
}
