import {airSize} from '../weather/solar-air.js';
import {earth} from '../weather/atmosphere.js';
import {airFunctions} from './atmosphere.js';
import {upperLayers} from './layers.js';
import {nightHorizon,nightZenith,sheetSpan,bankShadow,phaseLinear,phaseQuadratic} from './illumination.js';

// Linear scene radiance. The renderer owns final photographic exposure,
// the filmic curve and output colour space conversion.
const airHelpers=/*glsl*/`
vec3 nightAir(float h,float above){
  return mix(vec3(${nightHorizon}),vec3(${nightZenith}),max(above,smoothstep(.0,.16,h)))*airNight;
}
float sunPower(){return (1.-night)*lightMix.x*(1.-.86*rainfall)*(1.-.62*snowfall);}
vec3 beamColour(){
  return airSun;
}
float glint(float angleCos,float radius,float blur){
  return smoothstep(cos(radius+blur),cos(max(.0004,radius-blur)),angleCos);
}
// High ice fibres stretch across whole weather systems. Two slightly
// different shears prevent a rigid stripe from sliding over the cumulus.
float iceVeil(vec3 ray,float h,float t){
  if(t<=0.)return 0.;
  // Scale the world position, including observer motion, so the
  // pattern stays anchored to the sheet as the camera moves.
  vec3 p=(origin+ray*t+flow*2.16)*(.00024*1550./sheetHeights.y);
  vec2 bend=cloudGrain(p*.48,0.);
  vec3 u=vec3(.69*p.x+.58*p.z,p.z-.37*p.x,.38*p.y);
  u.y+=bend.g*.047+.018*bend.r;
  u.z+=bend.g*.04;
  vec2 threads=cloudGrain(u*vec3(.87,4.7,2.8),.05);
  vec2 ripples=cloudGrain(u*vec3(2.31,13.4,6.41),.37);
  float folds=.42*bend.g+.32*threads.g+.26*ripples.r;
  return smoothstep(.504,.751,folds)*smoothstep(.338,.624,bend.g)*smoothstep(.02,.43,h);
}
`;
// The same lunar contribution follows the directional sky in both modes.
const moon=/*glsl*/`  if(h>0.&&night>.01){
    float lunar=dot(ray,moonDir);
    float haloMoon=.22*pow(max(lunar,0.),148.)+.082*pow(max(lunar,0.),21.);
    float disc=glint(lunar,.021,pixelAngle);
    float albedo=0.;
    if(disc>0.){
      vec3 tangent=(ray-moonDir*lunar)/.021;
      float nz=sqrt(max(0.,1.-dot(tangent,tangent)));
      vec3 surface=tangent-nz*moonDir;
      vec2 mare=cloudGrain(surface*.285,1.3);
      albedo=(.68+.46*nz)*(.42+.64*smoothstep(.21,.62,mare.g)+.22*mare.r);
    }
    col+=lightMix.y*night*smoothstep(.015,.18,h)*(
      vec3(.54,.69,.97)*haloMoon+vec3(1.,.964,.86)*disc*albedo*1.84);
  }
`;
const cloudSources=/*glsl*/`
uniform vec3 cloudBeam,broadBeam,baseBeam,crestBeam,iceBeam,skyDiffuse;
uniform mat3 icePaths;
uniform vec2 sheetHeights;
uniform float airNight,fairDay,aureole;
uniform mat3 airColumn;
uniform vec3 returnDepth,aerosolReturn;
uniform vec4 bankScreen;
float bankShade(){return bankScreen.w*(1.-smoothstep(baseHeight,topHeight,heightASL));}
// Apply the same angular response to the ground table and altitude
// solver. The local cloud march later composites water over this sky.
vec3 directionalSky(vec3 full,float h,float mu){
  if(bankScreen.z<=0.||h<=0.||heightASL>=topHeight)return full;
  float path=inversesqrt(h*h+.0025);
  float exposed=exp(bankScreen.x*min(10.,bankScreen.y+path));
  float cone=inversesqrt(1.+aureole*max(0.,1.-mu));
  float overlap=cone*cone*cone;
  float shade=bankScreen.z*(1.-exposed)*(1.-exp(-23.*h))*
    (1.-smoothstep(baseHeight,topHeight,heightASL));
  float square=mu*mu;
  vec3 single=airColumn[0]*((1.+square)*path)*exp(-airColumn[1]*path);
  float phase=${phaseLinear}*mu+${phaseQuadratic}*(3.*square-1.);
  vec3 bounce=(airColumn[2]+aerosolReturn*phase)*(1.-exp(-returnDepth*path));
  // A shared opening admits extra forward scatter. In very clean air
  // the clear column can be dimmer than the cloud return. Keep that
  // diffuse source across the solar direction to avoid a dark ring.
  vec3 gap=single+bounce;
  vec3 diffuse=max(gap-full,vec3(0.));
  return mix(full,gap,shade*(1.-overlap))+diffuse*(shade*fairDay*overlap);
}
vec3 sheetSun(vec3 centre,mat3 paths,float altitude,float distance,float mu,float relief){
  float s=dot(solarDir,skyAxis);
  if(s>=.25||s<=-.13)return centre;
  float r=${earth.radius*1000}.+altitude;
  float delta=(distance*mu+(heightASL-altitude)*s)/r;
  float dip=sqrt(altitude*(${2*earth.radius*1000}.+altitude))/r;
  // To first order, a fractional height change shifts the tangent
  // by half as much in angular units (dip is proportional to sqrt(z)).
  delta+=.5*relief*dip;
  float visible=smoothstep(-.0046,.0046,s+delta+dip);
  vec3 lateral=delta>0.?paths[1]:paths[0];
  // Square-root interpolation follows the steep extinction around
  // the shadow and keeps blocked beams exactly zero.
  vec3 beam=mix(sqrt(centre),sqrt(lateral),min(1.,abs(delta)/${sheetSpan}));
  return visible*beam*beam;
}
vec3 throughAir(vec3 background,vec3 source,vec3 depth,float altitude,float distance){
  float mass=distance/max(1.,abs(altitude-heightASL));
  return mix(background,source,exp(-mass*depth));
}
`;
const highSky=/*glsl*/`
vec4 highIce(vec3 ray,float h,float t,float mu,vec3 background){
  if(h>.02&&cloud>0.){
    float wisps=iceVeil(ray,h,t);
    vec3 beam=sheetSun(iceBeam,icePaths,sheetHeights.y,t,mu,0.);
    vec3 shine=skyDiffuse+beam*1.65+vec3(.024,.039,.079)*night;
    shine=throughAir(background,shine,icePaths[2],sheetHeights.y,t);
    float strength=mix(.014,.054,smoothstep(.265,.64,cloud));
    return vec4(shine,wisps*strength*smoothstep(.0,.06,cloud)*(1.-.88*smoothstep(.5,.96,cloud)));
  }
  return vec4(0.);
}
`;
const groundTable=/*glsl*/`
uniform highp sampler3D daylightAir;
uniform float airGain;
uniform vec3 clearLoss;
vec3 clearAir(float h,float mu,float elevation){
  const vec3 size=vec3(${airSize.view}.,${airSize.sun}.,${airSize.back}.);
  float v=clamp(h,0.,1.),s=clamp(elevation,-1.,1.);
  float axis=inversesqrt(max(1.e-7,(1.-v*v)*(1.-s*s)));
  float az=clamp((mu-h*s)*axis,-1.,1.);
  vec2 sine=vec2(v,abs(s));
  vec2 root=sqrt(sine);
  vec2 p=root/(root+sqrt(vec2(1.)-sine));
  float day=${airSize.below}.+${airSize.sun-airSize.below-1}.*sign(s)*p.y;
  vec3 coord=vec3((size.x-1.)*p.x,day,(size.z-1.)*sqrt(.5-.5*az));
  vec3 l=texture(daylightAir,(coord+.5)/size).rgb;
  return l*l*l*(${airSize.range.toFixed(2)}*airGain);
}
`;

// Only the base transport differs. The altitude integral can also hit
// the ground, which a hemispherical table at sea level cannot see.
const groundRay=/*glsl*/`  float above=0.;
  vec3 col=clearAir(h,mu,s);
`;
const altitudeRay=/*glsl*/`  float z=max(.0005,heightASL*.001);
  float above=smoothstep(.5,1.2,z);
  vec2 finish=airEnd(z,h);
  vec3 col=airGlow(z,h,s,mu,0.,finish.x,32);
  if(finish.y>.5){
    // Bare ground of the planet, for views past the host's terrain.
    float rise=(${earth.radius}.*s+finish.x*mu)/${earth.radius}.;
    col+=airPass(z,h,finish.x)*airGain*groundAlbedo*
      (airSunAt(0.,rise)*max(0.,rise)*.31830989+airSoftAt(0.,rise));
  }
`;

export function skyLight(atmosphere,layered){
  const transport=atmosphere?airFunctions:groundTable;
  const deck=atmosphere?'airUnderDeck(col,rain*.85,above)':'mix(col,vec3(.164,.204,.295)*(1.-night),rain*.85)';
  const twilight=layered?(atmosphere?'  if(finish.y<.5)col+=sheetGlow(h,mu);\n':'  col+=sheetGlow(h,mu);\n'):'';
  return cloudSources+(layered?upperLayers:'')+/*glsl*/`
uniform vec3 airSun;
${transport}${airHelpers}
vec3 skyLight(vec3 ray,float h,float mu,float pixelAngle){
  float rain=smoothstep(.5,.96,cloud);
  float s=dot(solarDir,skyAxis);
${atmosphere?altitudeRay:groundRay}  col=directionalSky(col,h,mu);
  col=${deck};
  col+=nightAir(h,above);
  col=mix(col,horizonColor,rain*(1.-above)*(1.-smoothstep(-.062,.156,h)));
${twilight}${moon}  return col;
}
`+(layered?'':highSky);
}

// One angular evaluation per ray, shared by procedural layers and
// placements. The wider lobe controls penetration after the first event.
const layerPhase=/*glsl*/`
vec4 cloudPhase(float mu){
  float forward=max(0.,mu),squared=forward*forward;
  // A photon already deflected by haze has a wider distribution at
  // its first water droplet. Convolve the two angular distributions.
  float halo=.87*cloudLobe(mu,${.765*earth.g})+.13*cloudLobe(mu,${-.295*earth.g});
  return vec4(firstPhase(mu),squared*squared*squared,squared,halo);
}
`;

// The beam already includes 1/(4 pi). The first lobe has unit mean.
// A thin exposed edge gets only single scattering and incident skylight.
// Broader orders build up with local water and optical depth to the sun.
const bankLight=raised=>/*glsl*/`
vec3 lightCloud(float depth,float density,float h,vec4 phase,float front,float sunGain,float ceiling){
  float body=smoothstep(.0,.56,density);
  vec3 penetration=exp(-depth*vec3(1.,${raised?'(.493-.095*body)*(1.-.216*phase.z)':'.376'},${bankShadow.broad}));
  float rim=phase.y*(1.55-.76*density);
  float spread=(1.68+.72*rim)*body+.65*(1.-penetration.x);
  vec3 beam=mix(baseBeam,crestBeam,clamp(h,0.,1.));
  vec3 first=beam*(phase.x*penetration.x)+(broadBeam-cloudBeam)*(phase.w*penetration.y);
  vec3 deep=mix(broadBeam,skyDiffuse,.5*(1.-penetration.y));
  vec3 scattered=first+broadBeam*(spread*penetration.y)+deep*(.36*body*penetration.z);
  float open=smoothstep(.026,.68,h);
  float shadow=1.-.42*smoothstep(.15,.83,ceiling);
  vec3 ambient=skyDiffuse*mix(1.,.51+.74*open,body)*shadow;
  vec3 light=ambient*(1.-front*.24)+scattered*sunGain;
  float lead=smoothstep(.57,.97,cloud);
  light*=1.-.43*lead;
  light*=mix(vec3(1.),vec3(.49,.64,.823),rainfall);
  vec3 lunar=mix(vec3(.008,.015,.037),vec3(.057,.082,.149),
    lightMix.y*(penetration.y*.72+.22*h+rim*.09*penetration.y));
  return mix(light,lunar,night);
}
`;

// Preserve the shadowed underside and green cast of an organised bank.
// The ceiling probe shields the diffuse field independently of the beam.
const layerLight=(raised,forms)=>/*glsl*/`
vec3 lightCloud(float depth,float density,float h,vec4 phase,float front,float sunGain,float ceiling${forms?',float skyWeight':''}){
  float bank=strata.z*smoothstep(.31,.73,cloud);
  float floorLight=smoothstep(.07,.59,h);
  float lid=smoothstep(.04,.88,ceiling);
  float dusk=1.-smoothstep(.0,.25,dot(solarDir,skyAxis));
  float profile=smoothstep(.0,.56,density);
  float stretch=${raised?'1.-1./layerScale':'0.'};
  depth*=1.+.67*stretch;
  float soft=exp(-depth*(.443-.122*profile)*(1.-.27*phase.z));
  float through=exp(-depth);
  float rim=phase.y*(1.48-.88*density);
  float spread=(1.85+rim*(.87-.43*strata.z))*profile+.65*(1.-through);
  float body=1.-.81*bank*(.43+.57*lid);
  ${forms?`// A remote shadow still receives light from other directions.
  // Approximate the lower hemisphere with the ground return. Split
  // the upper one between the horizon, open sky and sunlit neighbours.
  // The broader order still penetrates according to the local column.
  vec3 fill=skyDiffuse;
  if(skyWeight<1.){
    vec3 ground=(baseBeam*(4.*max(0.,dot(solarDir,skyAxis)))+.54*skyDiffuse)*groundAlbedo;
    float skyView=(1.-lid)*(.42+.58*floorLight);
    vec3 overhead=mix(.5*broadBeam,skyDiffuse,skyView);
    vec3 shade=.5*ground+.25*horizonColor+.125*overhead+broadBeam*(.15+.115*soft);
    fill=mix(shade,skyDiffuse,skyWeight);
  }
  vec3 ambient=fill`:'vec3 ambient=skyDiffuse'}*mix(1.,.51+.82*floorLight,profile);
  ambient*=mix(vec3(1.),vec3(.36,.66,.82),bank);
  ambient*=body*(1.-.42*lid);
  vec3 sun=mix(baseBeam,crestBeam,clamp(h,0.,1.));
  float gain=sunGain*(1.23-.43*bank-.33*stretch)*(.89+.11*density-.23*stretch*(1.-profile));
  vec3 first=sun*(phase.x*through)+(broadBeam-cloudBeam)*(phase.w*soft);
  vec3 deep=mix(broadBeam,skyDiffuse,.5*(1.-soft));
  vec3 beam=(first+broadBeam*(soft*spread)+deep*(.36*profile*exp(-.14*depth)))*gain*mix(.53,1.,body);
  beam*=mix(vec3(1.),vec3(1.,.735,.234),.89*bank*(1.-dusk));
  beam*=1.-.61*strata.z*dusk;
  beam*=mix(vec3(1.),vec3(.29,.52,.78),bank*(1.-soft));
  float underside=1.-smoothstep(.115,.187+.176*strata.x,h);
  beam*=1.-(.86-.74*strata.z)*underside*(.58+.42*density);
  vec3 diffuse=skyDiffuse*(.45+.44*floorLight+.25*soft);
  vec3 lit=ambient+beam*exp(-2.36*midCover)+diffuse*midCover*(1.-.49*bank);${raised?`
  if(greenCast>0.){
    // The bright strip along the horizon reaches the lowest folds only.
    // This is what models the underside of a dark shelf.
    float low=1.-smoothstep(.02,.27,h);
    lit*=1.-.45*greenCast*bank*(1.-low)*(1.-floorLight);
    lit+=greenCast*bank*horizonColor*low*low*(.3+1.05*(1.-profile))*(1.-.5*lid);
    lit*=mix(vec3(1.),vec3(.84,1.09,.8),greenCast);
  }`:''}
  lit*=mix(vec3(1.),vec3(.49,.64,.823),rainfall);
  vec3 lunar=mix(vec3(.008,.015,.037),vec3(.057,.082,.149),
    lightMix.y*(soft*.72+.22*h+rim*.09*through));
  return mix(lit,lunar,night);
}
`;

export const cloudLight=(layered,raised,forms=0)=>layerPhase+(layered?layerLight(raised,forms):bankLight(raised));
