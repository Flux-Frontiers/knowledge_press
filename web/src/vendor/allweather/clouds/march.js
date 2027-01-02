import {Scene} from 'three';
import {volumeUniforms,cloudShape} from './density.js';
import {skyLight,cloudLight} from './light.js';
import {solarRadius,discLimit,bankShadow} from './illumination.js';
import {shadowLookup,airShafts} from './sunbeams.js';
import {rainVeil,soakedAir,showerVeil} from './curtain.js';
import {formField,formSegments} from './form-field.js';
import {formExtinction} from './form-light-grid.js';
import {cloudLobes,formOptics,formPhase,formColour} from './form-optics.js';
import {skyStars} from './lens.js';

export const quadShader=/*glsl*/`
varying vec2 uvSky;
void main(){
  uvSky=uv;
  gl_Position=vec4(position.xy,0.,1.);
}`;

const flatGround=/*glsl*/`
float groundLimit(float h){
  return h<-.00001?max(0.,heightASL)/-h:1.e7;
}`;

// The host draws the distance of its land, zero where there is none. landGrid
// is the size of that picture, and z is one when its first row is the top and
// negative without land. Two distances across a ridge are never mixed. A
// cloud behind a hill ends at the hill, at any height of the eye.
const landGround=/*glsl*/`
uniform sampler2D landRange;
uniform vec3 landGrid;
float landDistance(){
  if(landGrid.z<0.)return 0.;
  vec2 at=vec2(uvSky.x,mix(uvSky.y,1.-uvSky.y,landGrid.z));
  return textureLod(landRange,(floor(at*landGrid.xy)+.5)/landGrid.xy,0.).r;
}
float groundLimit(float h){
  float sea=h<-.00001?max(0.,heightASL)/-h:1.e7,land=landDistance();
  return land>0.?min(land,sea):sea;
}`;

// Internal opt-in for the study's terrain receiver. Ordinary skies, including
// their reflection depth, and the standalone HDR panorama keep the full sky.
export const terrainMatte=Symbol('terrainMatte');

// Shared by the trace and both receivers. The near reference is 1/16
// of the clear distance, close to the visible wall at the field scale.
export const terrainProfile=Object.freeze({
  near:750,clear:12000,inner:24500,outer:29000,rim:.03,
  ridgeStart:24000,ridgeEnd:46000,fadeStart:3500,fadeEnd:11200
});
const {near,clear,inner,outer,rim,ridgeStart,ridgeEnd,fadeStart,fadeEnd}=terrainProfile;

// The receiver and the trace intersect the same reference plane. Fade back
// to normal sky well inside the mesh, before the geometric skyline.
export const terrainRange=/*glsl*/`
uniform vec4 terrain;
float valleyRadius(vec3 dir){
  if(dir.y>=0.)return 1.e7;
  return length(terrain.xy+dir.xz*(terrain.w/max(.00001,-dir.y)));
}
float valleyCover(float radius){
  // Seen from low down the whole rim is a few rows of pixels. Keep it at
  // least ${(Math.atan(rim)*180/Math.PI).toFixed(1)} degrees wide, or the sky beside it bleeds into the land.
  float begin=min(${inner}.,terrain.w/(terrain.w/${outer}.+${rim}));
  return terrain.z*(1.-smoothstep(begin,${outer}.,radius));
}`;

const terrainSky=/*glsl*/`
  float radius=valleyRadius(ray);
  float coverGround=valleyCover(radius);
  vec3 sky=vec3(0.);
  // The valley already supplies the air behind these clouds. The bare
  // planet integral is needed only outside it or behind an upper sheet.
  if(coverGround<1.||heightASL>sheetHeights.x)sky=skyLight(ray,h,sunCos,halfPixel);`;

// Where the mesh fills the background, filter premultiplied cloud light
// and transmission together. Keep alpha in metres for reprojection, using
// a common near plane for this footprint so the receiver can invert it.
const terrainBackground=/*glsl*/`
  float depth=distanceSum+trans*${clear}.*layerScale;
  // The march stops short of zero. Nothing bright may show through that.
  trans=max(0.,trans-.008)/.992;
  float background=1.;
  if(terrain.z>0.&&landDistance()>0.){
    // One encoding for all land. Towards the skyline closed cloud keeps its
    // own distance, as it does against the sky. A change of it would draw
    // the horizon or the ridges across the clouds in front.
    // Inside a cloud the eye sees closed walls close by. They keep
    // their own distance, which the receiver also reads as closed. The
    // common plane would make the depth jump along the horizon and leave a
    // line there in the history.
    float enclosed=(1.-smoothstep(1000.,2400.,depth))*(1.-smoothstep(0.,.02,trans));
    float plane=mix(min(depth,${fadeStart}.*layerScale),${near}.*layerScale,coverGround);
    depth=mix(mix(plane,${clear}.*layerScale,trans),min(depth,${near}.*layerScale),enclosed);
    // At the distant ridges hand back to the original depth fade. Its
    // remaining sky weight is 1 - (1 - coverGround) * fade. Only the
    // uncovered part of that weight may contain the bare planet.
    float fade=smoothstep(${fadeStart}.,${fadeEnd}.,depth/layerScale)*(1.-smoothstep(${ridgeStart}.,${ridgeEnd}.,radius));
    float open=(1.-coverGround)*(1.-fade);
    if(coverGround>0.)background=open/(open+coverGround);
  }
  colour+=sky*(trans*background);`;

// Use the extinction-weighted mean distance on both paths. This keeps
// three-band extinction out of the inner march. Colour is premultiplied.
const cloudAir=(atmosphere,forms,lowHaze,matte)=>/*glsl*/`if(trans<${atmosphere?'.997':'.99999'}){
    float distance=distanceSum/(1.-trans);
    float airShadow=bankShade();
    // The short cloud shell saves march steps. Only the air path needs
    // the true chord to the same altitude. Reprojection keeps the original
    // depth and the ground hit stays a separate geometric edge.
    if(fairDay>0.&&heightASL<baseHeight${forms?'&&bankWeight>0.':''}){
      float slopeAir=max(.00001,h);
      float shortPath=${forms?'bankDistance/bankWeight':'distance'};
      float level=cloudLevel(shortPath,slopeAir,heightASL);
      float chord=sheetDistance(slopeAir,baseHeight+layerDepth*clamp(level,0.,1.));
      float restore=fairDay*(1.-smoothstep(baseHeight-90.,baseHeight,heightASL));
      float extra=restore*max(0.,chord-shortPath)${forms?'*min(1.,bankWeight/(1.-trans))':''};
      // The local shadow occupies only its fraction of the longer column.
      airShadow*=distance/max(.001,distance+extra);
      distance+=extra;
    }
    ${matte?`// The longer path to the real shell still ends at the land.
    float solid=landDistance();
    if(solid>0.)distance=min(distance,solid);
    `:''}float cover=smoothstep(.43,.93,cloud);
    float water=.000086*cover+.00112*bankMist;
    vec3 veil=horizonColor*vec3(.68,.75,.9);${atmosphere?`
    colour=mix(veil*(1.-trans),colour,exp(-distance*water));
    float eyeKm=max(.0005,heightASL*.001);
    float cloudKm=.001*distance;
    float above=smoothstep(.5,1.2,eyeKm);
    vec3 front=airGlow(eyeKm,h,dot(solarDir,skyAxis),sunCos,0.,cloudKm,10);
    front=airUnderDeck(front,.85*smoothstep(.5,.96,cloud),above);
    vec3 passAir=airPass(eyeKm,h,cloudKm);
    // Air in shadow sees the diffuse field. Solar in-scattering
    // vanishes at night, but the moonlit air remains.
    ${lowHaze?`if(lowerView>0.){
      // The mean light on low air comes from the bright horizon and the
      // ground as well as the zenith. The wavelength dependence of the
      // scattering is already in passAir, so blue incident light would
      // count it twice. This holds for every cloud at any distance.
      vec3 incident=mix(skyDiffuse,horizonColor,.56*lowerView);
      // The part above the deck still receives sunlight. Weight its
      // contribution by the transmission back to the eye.
      float openPath=max(0.,1.-(topHeight-heightASL)/max(1.,h*distance));
      float available=lowerView*openPath*passAir.g;
      front=mix(front,incident*(1.-passAir),airShadow*(1.-available));
      // The remote side of the curved bank can fall between probes.
      // As its green-band transmission vanishes, converge to the same
      // radiance as a clear tangent ray, including at a partial hit.
      float tangent=1.-smoothstep(.02,.085,abs(h));
      float veilWeight=lowerView*tangent*smoothstep(.40,.85,1.-passAir.g);
      front=mix(front,${matte?'mix(sky,horizonColor,coverGround)':'sky'},veilWeight);
      passAir*=1.-veilWeight;
    }else `:''}front=mix(front,skyDiffuse*(1.-passAir),airShadow);
    front+=nightAir(h,above)*(1.-passAir);
    colour=colour*passAir+front*(1.-trans);`:`
    vec3 source=mix(mix(sky,skyDiffuse,airShadow),veil,cover);
    colour=mix(source*(1.-trans),colour,exp(-distance*(clearLoss+water)));`}
  }
  `;

const stormShade=/*glsl*/`if(stormTiming.y>0.){
          float belly=(1.-smoothstep(.09,.62,y))*stormTiming.y;
          float heavy=belly*smoothstep(.13,2.1,lightDepth+.71*ceiling);
          radiance*=mix(vec3(1.),vec3(.39,.5,.68),heavy);
        }
        if(vortexDisc.w>0.){
          // The thick turning deck lets less light through its base.
          radiance*=mix(vec3(1.),vec3(.3,.36,.45),min(1.,vortexShade(p.xz))*(1.-smoothstep(.2,.8,y)));
        }
        if(charge>0.)radiance+=lightDischarge(p,density,y);`;

// The ordinary bank is 478 m deep. Equal steps move with the jitter on the
// whole ray, so that the history can average them.
const ordinaryMarch=(layered,panorama)=>/*glsl*/`if(span>0.){
    float slope=dot(skyAxis,sunDir);
    float front=smoothstep(.43,.93,cloud);
    float sunGain=1.-.63*front;
    vec4 phaseLight=cloudPhase(mu);
    float stepSize=span/float(steps);
    float distance=bounds.x+stepSize*(.054+.892*n);
    // At a grazing angle a step spans a long slanted segment. Keep
    // lateral detail when its footprint is still resolvable. The
    // resolved pixel spans twice a moving half-resolution sample grid.
    float lateral=halfPixel*(bounds.x+span*.245);
    // An additional integration sample at a cut must not change the
    // physical spectrum. The spatial LOD follows the nominal spacing.
    float spacing=span/sampleBudget;
    float filterLevel=clamp(log2(max(spacing/14.,lateral*.57))*.55,0.,2.77);
    float absorb=cloudExtinction();
    for(int i=0;i<${panorama?320:128};i++){
      if(i>=steps||trans<.008)break;
      float y=cloudLevel(distance,h,heightASL);
      vec3 p=origin+ray*distance;
      float density=cloudDensity(p,y,filterLevel,true);
      if(density>.002){
        float mass=1.-exp(-density*stepSize*absorb);
        float solarRise=slope+distance*(mu-h*slope)/airRadius;
        float lightDepth=sunlight(p,y,solarRise,density);
        float ceiling=lightSteps<4?density:cloudDensity(p+skyAxis*33.,y+33./layerDepth,.83,false);
        ${layered?`// Reuse the measured column at low quality. A single
        // density sample on the frayed underside can miss a solid roof.
        if(lightSteps<4)ceiling=max(ceiling,strata.z*.88*smoothstep(.7,4.,lightDepth));`:''}
        vec3 radiance=lightCloud(lightDepth,density,y,phaseLight,front,sunGain,ceiling);
        ${stormShade}
        colour+=trans*mass*radiance;
        distanceSum+=trans*mass*distance;
        trans*=1.-mass;
      }
      distance+=stepSize;
    }
  }`;

// A curved world can supply its own ground intersection and local axes.
// Density, sunlight and the marching integrator stay identical.
export function makeCloudTrace({
  volume,intersection=flatGround,shadow=shadowLookup,
  terrain=false,
  curtain=rainVeil,column=soakedAir,beams=airShafts,atmosphere=false,layered=false,forms=0,raised=forms>0,panorama=false,network='',attenuated=false,calm=false
}={}){
  const matte=terrain&&atmosphere&&forms>0&&!panorama;
  const lowHaze=atmosphere&&layered&&forms>0;
  const source=/*glsl*/`
precision highp float;
varying vec2 uvSky;
${panorama?'uniform vec2 stripe;':`uniform mat4 cameraBasis;
uniform float aspect,tanFov;
uniform vec2 offset;`}
uniform float jitter;
uniform vec2 pixelSize;
uniform int steps,mode,lightSteps;
uniform float sampleBudget,bow;
uniform float flashScale;
uniform vec4 discharge;${attenuated?'\nuniform vec4 formSunLoss;':''}
${volume??volumeUniforms(layered,raised)}
${cloudShape(layered,raised)}
${formField(forms,false,layered)}
${skyLight(atmosphere,layered)}
${forms?(network?formPhase+network:formOptics)+formColour(atmosphere,layered):cloudLobes}
${cloudLight(layered,raised,forms)}
${curtain}
${layered?showerVeil:''}
${shadow}
${column}
${beams}
${matte?landGround+terrainRange:intersection}
// Longer intervals near the horizon sample a prefiltered version of the
// volume. The close light taps are kept tight to recover the small lobes.
vec3 lightDischarge(vec3 p,float rho,float height){
  vec3 delta=(p-flashPoint)/flashScale;
  vec3 q=delta*vec3(.003,.004,.003);
  float nearby=dot(q,q);
  if(nearby>11.)return vec3(.016,.022,.035)*charge;
  // Two channels of scattered light. The short blue-white return
  // originates at the channel, the slower lobe fans out in the cloud.
  float age=max(0.,discharge.w);
  // Hold the charge pockets in world space while the density field moves.
  // All strokes sample the same mask, with a different intensity in time.
  vec2 wisps=cloudGrain(delta*.0024+.53,.35);
  float depth=.17+.83*smoothstep(.16,.71,wisps.x+.42*wisps.y-.25);
  float arc=exp(-nearby*5.7);
  float spread=exp(-nearby*(1.97-.85*smoothstep(.0,.47,age)));
  vec3 branch=q-vec3(.75,.31,-.23);
  vec3 pocket=q+vec3(.63,-.23,-.09);
  float reach=exp(-dot(branch,branch)*3.49);
  float fork=exp(-dot(pocket,pocket)*4.95);
  float scattered=(.088+.91*rho)*depth${forms?'*exp(-rho*(1.15+nearby))':''};
  float energy=charge*(.023+1.16*spread+3.89*arc)+discharge.x*(.38+6.6*arc)*spread;
  float flicker=(2.3*fork+reach)*discharge.x;
  vec3 glow=vec3(.318,.346,1.)*discharge.z*(1.37*spread+reach*1.72+fork*.79);
  return (vec3(.474,.564,1.)*(energy+flicker)+glow)*scattered*(1.+.32*height);
}
float sunlight(vec3 p,float h,float solarRise,float density){
  float tau=1.27*density;
  ${forms?`if(cloud<=0.&&stormTiming.y<=0.&&vortexDisc.w<=0.)return 0.;
  // An isolated form may lie entirely below the ordinary bank.
  float entry=0.;
  if(h<0.&&solarRise>.00001)entry=-h*layerDepth/solarRise;
  if(h>1.&&solarRise<-.00001)entry=(1.-h)*layerDepth/solarRise;`:''}
  float d=6.4;
  // xy advance the probe distance and zw weight the optical path in metres.
  vec4 stride=vec4(1.81,6.,.835,6.);
  float lod=.0,lodStep=.445;
  ${layered?`${raised?'int firstTap=0;\n  float extra=0.;':''}
  // Truncating the high-quality sequence reaches only 38 m at
  // low and 141 m at medium. Spread the same taps across the bank
  // so even the three-tap path checks the far side (~257 m).
  if(lightSteps<4){
    d=13.;stride=vec4(3.9,12.,1.45,17.);
    lod=.245;lodStep=.91;
  }else if(lightSteps<6){
    stride=vec4(2.2,4.4,.935,5.6);
    lodStep=.53;
    ${raised?`// Interpolate the 6.4 m probe between the primary density and
    // the 18.48 m probe. Split its 11.584 m weight in that ratio.
    // The form chord has its own integral and must not enter twice.
    tau+=7.572*density;
    extra=4.012;
    d=18.48;
    firstTap=1;`:''}
  }`:''}
  for(int i=${layered&&raised?'firstTap':'0'};i<6;i++){
    if(i>=lightSteps)break;
    float probe=d*layerScale;
    float y=h+${forms?'(entry+probe)':'probe'}*solarRise/layerDepth;
    if(y>=1.||y<0.)break;
    float mass=cloudDensity(p+sunDir*${forms?'(entry+probe)':'probe'},y,float(i)*lodStep+lod,${raised?'i==0':'i<2'}&&lightSteps>3);
    tau+=mass*(d*stride.z+stride.w${layered&&raised?'+extra':''});
    ${layered&&raised?'extra=0.;':''}
    if(tau>${bankShadow.stop}.)break;
    d=stride.x*d+stride.y;
  }
  // A ray just short of the cutoff picks up one more long interval.
  // Make both paths converge before the exit. At the cutoff direct
  // light is spent but the broadest order still transmits almost half.
  float opaque=fairDay*smoothstep(${bankShadow.stop/2}.,${bankShadow.stop}.,tau);
  return mix(${bankShadow.extinction}*tau,1./${bankShadow.broad},opaque);
}
${raised?`// Uniform steps in reciprocal distance keep the first kilometres
// stable on a long horizon ray. The metric width of a cell grows
// towards the far end. One division, no extra volume taps.
float projectedStride(float depth,float unit){
  float f=depth*unit;
  return depth*f/max(.00001,1.-f);
}`:''}
vec4 trace(vec3 ray){
  float h=dot(skyAxis,ray),mu=dot(sunDir,ray),sunCos=dot(solarDir,ray);
  float halfPixel=pixelSize.y*${panorama?'1.570796327':'tanFov*1.4'};
  ${atmosphere||forms?'':`if(mode==0&&h< -halfPixel&&heightASL<baseHeight-90.${layered?'&&showerCell.z<=0.':''})return vec4(horizonColor,12000.);`}
  vec3 bounds=cloudRange(heightASL,h,groundLimit(h));${atmosphere?`
  // The shortened cloud shell must not project over the real planet.
  if(h<0.&&heightASL<baseHeight&&airEnd(max(.0005,heightASL*.001),h).y>.5)bounds.y=bounds.x;`:''}
  ${matte?terrainSky:'vec3 sky=skyLight(ray,h,sunCos,halfPixel);'}
  ${layered?raised?`mat4 sheets=upperSky(sky,ray,h,sunCos,halfPixel);
  sky=sheets[0].rgb;`:
    'if(h>0.)sky=upperSky(sky,ray,h,sunCos,halfPixel)[0].rgb;':`float iceAt=sheetDistance(h,sheetHeights.y);
  vec4 ice=highIce(ray,${raised?'abs(h)':'h'},iceAt,sunCos,sky);
  ${forms?'ice.a*=smoothstep(.0,.11,cloud);':''}
  sky=mix(sky,ice.rgb,ice.a);`}
  // Light surface mist is confined to the low exponential layer.
  // Thick fog and the night veil can also fill the whole bank.
  float bankMist=haze*max(night,smoothstep(.06,.38,haze));
  float trans=1.,distanceSum=0.;${forms?'\n  float bankWeight=0.,bankDistance=0.;':''}${lowHaze?`
  // The sides still see the lower hemisphere halfway up the layer.
  // Fade out before overBank starts lighting the upper faces.
  float lowerView=layerScale>1.?fairDay*(1.-smoothstep(.60,.735,(heightASL-baseHeight)/layerDepth)):0.;`:''}
  vec3 colour=vec3(0.);
  float span=bounds.y-bounds.x;
  vec2 texel=${panorama?'vec2(min(uvSky.x,1.-uvSky.x),stripe.x+uvSky.y*stripe.y)/pixelSize':'gl_FragCoord.xy'};
  vec3 rnd=fract(texel.xyx*vec3(.1031,.103,.0973));
  rnd+=dot(rnd,rnd.yzx+33.33);
  float noise=fract((rnd.x+rnd.y)*rnd.z);
  ${!raised?`// Scramble the first sample across rows in a layered sky. Thin, oblique
  // decks otherwise expose the interleaved pattern at a camera cut.
  float n=fract(52.9829*fract(dot(texel,vec2(.06711056,.00583715)))+jitter);${layered?'\n  n=fract(n+noise);':''}`:
  panorama?`// The panorama has no spatial resolve pass.
  float n=fract(52.9829*fract(dot(texel,vec2(.06711056,.00583715)))+noise);
  float far=0.;`:`// Each 3 x 3 neighbourhood visits all nine strata once. Randomise
  // inside the stratum so thin oblique decks do not develop bands.
  float stratum=dot(floor(texel),vec2(3.,2.));
  float n=fract((stratum+(layerScale>1.?mix(noise,.5,.35):noise))/9.);
  // Nine strata leave nine faint contours per cell. A settling view has
  // time for a stratified average at each pixel, from a random start.
  if(jitter>=1.)n=noise;
  // In motion move the whole ray on, so that the history averages the
  // strata of a distant bank instead of keeping them on the screen.
  float far=${layered?'layerScale>1.?1.:':''}step(1.,jitter);`}
  ${raised?`if(${forms?'groundLimit(h)>0.':'span>0.&&(cloud>0.||stormTiming.y>0.||vortexDisc.w>0.)'}){
    float slope=dot(skyAxis,sunDir);
    float front=smoothstep(.43,.93,cloud);
    float sunGain=1.-.63*front;
    float absorb=cloudExtinction();
    vec4 phaseLight=cloudPhase(mu);
    // Keep the bank's filter continuous across the sides of each box.
    // A cut spends more samples but should preserve the physical spectrum.
    // Use the continuous footprint of the outer shell, even where an
    // empty gap opens up at the base. Close cells have tighter spacing.
    float filterSpan=bounds.z-bounds.x;
    float lateral=halfPixel*(bounds.x+filterSpan*.245);
    float focus=.94*(1.-smoothstep(0.,170.*layerScale*layerScale,bounds.x));
    float lod=log2(max(.001,max(filterSpan/(sampleBudget*14.),lateral*.57)/layerScale));
    float filterLevel=clamp(lod*.55,0.,2.77);
    filterLevel=mix(filterLevel,clamp((lod+.64)*${layered?'1.19':'.98'},0.,5.6),focus);
    float fineAtEye=.42*focus*filterLevel;
    ${layered?`// Prefilter wide cells on grazing rays. A single bank footprint
    // prevents a change of mip where a box clips the integration range.
    filterLevel=max(filterLevel,clamp((lod+.73)*(1.-focus),0.,3.7));
    // The squared spacing of the near-eye quadratic sequence grows
    // linearly with distance. Prefilter the fine layer at that footprint,
    // independent of how many form boundaries split the ray.
    float cone=.36*filterSpan/(sampleBudget*sampleBudget*layerScale*layerScale);
    filterLevel=max(0.,filterLevel-1.11*(1.-1./layerScale));
    float grazing=.65*focus*smoothstep(22000.,85000.,filterSpan);`:''}
    // Anchor the near samples when the far edge moves rapidly on a
    // tangent ray. Short paths retain the full budget. The integral
    // always stops at the actual bank boundary.
    // Towards the horizon give some of the near cells to the far end. The
    // last ones would otherwise be longer than a cloud and cut it in slabs.
    float anchor=mix(7550.,16000.,smoothstep(12000.,30000.,span))+.58*bounds.x;
    float reach=span*(1.+3.*smoothstep(1000.,3800.,span));
    float endRange=max(span,clamp(reach,0.,40000.));
    float unit=endRange/((anchor+endRange)*anchor*float(steps));
    ${forms&&layered?`// Keep the underside lighting on the climb. The upper faces
    // come into view across the last quarter of the bank.
    float overBank=smoothstep(topHeight-.25*layerDepth,topHeight,heightASL);
    // Looking down, forward scatter also carries light up from
    // below a self-shadowed fold. Ease in over six degrees at the horizon.
    float groundView=.88*overBank*smoothstep(0.,.1045,-h);
    float bankDepth=0.,bankSun=1.,bankSky=1.;`:''}
    ${forms?formSegments(forms,layered):`float start=bounds.x,width=span;
    int countHere=steps;
    // A linear progression of cell widths gives a quadratic distribution
    // near the lens. Their sum is exactly width, even on a jittered ray.
    float cell=width/float(countHere);
    float nearEye=focus;
    float growth=2.*nearEye*cell/float(countHere);
    float stepSize=cell*(1.-nearEye)+.5*growth;
    if(layerScale>1.)stepSize=min(width,projectedStride(anchor,unit));
    float phase=.054+.892*fract(n+jitter*max(far,1.-smoothstep(70.,150.,start)));
    float distance=start+stepSize*phase;
    float litAt=-100.,lightDepth=0.,ceiling=0.;
    for(int i=0;i<${panorama?320:128};i++){
      if(i>=countHere||trans<.008)break;`}
      float y=cloudLevel(distance,h,heightASL);
      vec3 p=origin+ray*distance;
      float level=filterLevel-fineAtEye*max(0.,1.-distance*.00076/layerScale);
      ${layered?`level=max(level,focus*.5*log2(max(1.,(distance-bounds.x)*cone)));
      // In an elevated field a single ray can run to the horizon.
      // Limit its near filter by distance to this sample, especially
      // while crossing the outer shell in a climb.
      if(layerScale>1.)level=min(level,max(.72,log2(1.54+distance*.00131/layerScale))+grazing);`:''}
      ${forms?`float bankDensity=0.;
      if(inBank)bankDensity=cloudDensity(p,y,level,true);${layered?`
      // A dense cell over 1.44 optical depths can hide its whole leading
      // edge between two probes. Replay only this interval and the last
      // empty one, before committing any extinction. The cap prevents a
      // retry from splitting again. Resume at the original cell boundary.
      if(stepSize*bankDetail>32.*layerScale){
        if(bankDensity>.002){
          bankLeft=stepSize+dryWidth;
          frontEdge-=bankLeft;
          fineStride=min(32.*layerScale,.25*stepSize);
          dryWidth=0.;
          continue;
        }
        dryWidth=stepSize;
      }`:''}
      float formDensity=local.x*${formExtinction}/absorb;
      float density=bankDensity+formDensity;`:'float density=cloudDensity(p,y,level,true);'}
      if(${forms?'!inBank||':''}density>.002){
        float mass=${forms?'!inBank?formMass:':''}1.-exp(-density*stepSize*absorb);
        // A form group always gets a fresh light probe. The bank may
        // share probes in the opaque tail, within the same span.
        ${forms?`float profile=local.y/max(.000001,local.x);
        if(!inBank||trans>.25||distance-litAt>38.||(local.x>0.&&abs(sampledLight.a-profile)>.13)){`:
          'if(trans>.25||distance-litAt>38.){'}
          ${forms?'float roomLight=1.;':''}
          float solarRise=slope+distance*(mu-h*slope)/airRadius;
          lightDepth=sunlight(p,y,solarRise,${forms?'bankDensity':'density'});
          if(lightSteps>=4${forms?'&&inBank':''}){
            ceiling=cloudDensity(p+skyAxis*(33.*layerScale),y+33.*layerScale/layerDepth,.83,false);
          }${forms?'else ceiling=bankDensity;':''}
          ${forms?`vec4 formSun=formLighting(p,distance*halfPixel,nearby,centreWater);
          if(within>0.){
            // The same rooms let the sun in from its side.
            float open=within*(1.-smoothstep(420.,1250.,distance));
            vec3 to=p+flow+sunDir*24.;
            vec3 folds=vec3(formFold(to,true,.8),formFold(to+sunDir*62.,true,1.4),formFold(to+sunDir*190.,false,0.));
            float shade=dot(smoothstep(vec3(.485),vec3(.625),folds),vec3(.4,.35,.25));
            formSun.r=mix(formSun.r,.15+.04*min(formSun.r,20.)+30.*shade*shade,open);
            formSun.gb=mix(formSun.gb,vec2(1.-shade,1.-.8*shade),open);
            formSun.a=mix(formSun.a,2.+45.*shade,open);
            // Beyond the rooms the cloud closes. It glows towards the sun
            // and falls off to a dark blue grey on the other side.
            float towards=max(0.,mu);
            float glow=.5+.55*pow(towards,3.)+.7*pow(towards,14.);
            float lit=(1.-shade)*(1.-shade)*(.3+.7*towards*towards);
            roomLight=mix(1.,mix(glow,.4+1.6*lit,open),within);
          }
          ${layered?`if(inBank){
            // Separate self-shadow from the penumbra cast by a placement.
            bankDepth=lightDepth+(1.-overBank)*formSun.r;
            bankSun=mix(1.,smoothstep(0.,1.,formSun.b),overBank);
            bankSky=bankSun*(1.-groundView*smoothstep(2.,7.,bankDepth));${lowHaze?`
            // From below the exposed sides still see the ground and
            // neighbouring clouds when their own column hides the sun.
            if(lowerView>0.)bankSky*=1.-.66*lowerView*smoothstep(1.,6.,bankDepth);`:''}
          }`:''}
          formSun.r+=lightDepth;
          formSun.gb*=exp(-lightDepth*vec2(.73,.38));
          lightDepth=formSun.r;
          // Share vertical cover in both directions. The bank contributes
          // its existing 33 m probe and the placements their full columns.
          float bankCover=ceiling;
          if(inBank)ceiling=max(ceiling,1.-exp(-.39*formSun.a));
          formSun.a+=1.98*bankCover;
          sampledLight.a=-1.;
          if(local.x>.0){
            vec4 physical=vec4(min(1.,local.x),local.yzw/local.x);
            ${attenuated?`// The same density weights as the medium mixture. Shield
            // folds more than exposed caps; leave sky fill and bank light alone.
            float loss=dot(centreWater,formSunLoss)/local.x;
            float gain=sunGain*(1.-loss*(1.-.5*formSun.g));
            `:''}sampledLight=vec4(lightForm(p,physical,formSun,mu,phaseLight.x,slope,h,${attenuated?'gain':'sunGain'}${lowHaze?',lowerView':''}),profile);
            sampledLight.rgb*=mix(vec3(.8,.92,1.1)*roomLight,vec3(roomLight),smoothstep(.1,.8,roomLight));
          }`:''}
          litAt=distance;
        }
        ${forms?'':'if(lightSteps<4)ceiling=density;'}
        ${forms?`float fraction=formDensity/density;
        // Placed volumes already use real distances.
        float bankMass=trans*mass*(1.-fraction);
        bankWeight+=bankMass;
        bankDistance+=bankMass*distance;
        if(!inBank)ceiling=0.;
        ceiling=clamp(ceiling,0.,1.);`:''}
        ${layered?`// Reuse the measured column at low quality. A single
        // density sample on the frayed underside can miss a solid roof.
        if(lightSteps<4)ceiling=max(ceiling,strata.z*.88*smoothstep(.7,4.,lightDepth));`:''}
        ${forms?`vec3 radiance=vec3(0.);
        if(bankDensity>.0)radiance=${layered?
          'lightCloud(bankDepth,bankDensity,y,phaseLight,front,sunGain*bankSun,ceiling,bankSky)':
          'lightCloud(lightDepth,bankDensity,y,phaseLight,front,sunGain,ceiling)'};
        if(local.x>.0){
          radiance=mix(radiance,sampledLight.rgb,fraction);
          y=clamp(mix(y,profile,fraction),0.,1.);
        }`:'vec3 radiance=lightCloud(lightDepth,density,y,phaseLight,front,sunGain,ceiling);'}
        ${forms&&layered?`// Applying a sheet to every contribution behind it, including
        // the sky, gives the same weights as splitting the integral there.
        if(distance>sheets[3].x){
          vec4 sheet=sheets[1];
          if(distance>sheets[3].y)sheet=sheets[2];
          radiance=radiance*sheet.a+sheet.rgb;
        }`:forms?'if(distance>iceAt)radiance=mix(radiance,ice.rgb,ice.a);':''}
        ${stormShade}
        colour+=trans*mass*radiance;
        distanceSum+=trans*mass*distance;
        trans*=1.-mass;
      }
      ${forms?'':`if(layerScale>1.){
        start+=stepSize;
        if(start>=bounds.y)break;
        stepSize=min(bounds.y-start,projectedStride(anchor+(start-bounds.x),unit));
        distance=start+stepSize*phase;
      }else{
        distance+=stepSize+phase*growth;
        stepSize+=growth;
      }`}
    }
    ${forms?'}':''}
  }`:ordinaryMarch(layered,panorama)}
  ${forms||!raised?'':layered?`// The entire ordinary bank lies below the sheets.
  if(heightASL>sheetHeights.x&&h<0.)colour=colour*sheets[2].a+sheets[2].rgb*(1.-trans);`:
    'if(heightASL>sheetHeights.y&&h<0.)colour=mix(colour,ice.rgb*(1.-trans),ice.a);'}
  ${cloudAir(atmosphere,forms,lowHaze,matte)}${matte?terrainBackground:'colour+=sky*trans;'}
  ${forms?`// Shreds blur the disc before thicker cloud leaves only its glow.
  // A wider image of the same light is dimmer.
  float smear=.0105*(1.-smoothstep(.45,.98,trans));
  float seen=smoothstep(.12,.7,trans)*pow(${solarRadius}/(${solarRadius}+smear),2.);
  float disk=glint(sunCos,${solarRadius},max(.00053,halfPixel)+smear);`:
  `float seen=smoothstep(.011,.09,trans);
  float disk=glint(sunCos,${solarRadius},max(.00053,halfPixel));`}
  vec3 core=beamColour();
  colour+=core*disk*sunPower()*${discLimit}.*trans*seen${layered?'*exp(-5.3*midCover)':''};
  ${layered?'if(showerCell.z<=0.)':''}colour=showerLight(colour,ray,h,sunCos,bounds.x,trans);
  // The unbroken solar column is already in the sky integral.
  if(heightASL<baseHeight&&span>0.&&cloud>.06){
    float roof=${layered?'distanceSum+trans*bounds.y':'bounds.x'};
    // Ordinary open sky already includes direct aerosol scattering.
    // The localised shaft model also traces beams through dry slots.
    float receiver=cloudPath>0.?1.:1.-trans;
    if(receiver>.001)colour+=sunWindow(origin,ray,roof,mu)*smoothstep(.06,.42,cloud)*receiver;
  }
  // A ground hit is a geometric edge. The height-aware solver already
  // stops at the planet. Filter the flat fallback over one pixel only.
  float aerial=${atmosphere?'0.':'(1.-smoothstep(-halfPixel,halfPixel,h))*(1.-smoothstep(baseHeight-90.,baseHeight,heightASL))'};
  ${forms?'aerial*=trans;':''}
  // The storm is viewed through the same low, wet valley as the distant
  // terrain. Integrate two exponential layers up to open sky. At grazing
  // angles the curvature of the atmosphere limits the effective path.
  float height=max(0.,heightASL-12.);
  float wetColumn=(.070*rainfall+.109*snowfall)*exp(-height/118.);
  float fogColumn=.315*haze*exp(-height/9.);
  float lowAir=wetColumn*inversesqrt(max(h,0.)*max(h,0.)+.0032)
    +fogColumn*inversesqrt(max(h,0.)*max(h,0.)+.00026);
  aerial=1.-(1.-aerial)*exp(-lowAir);
  colour=mix(colour,horizonColor,max(aerial,bankMist*.71));
  float droplets=1.;
  ${layered?`if(showerCell.z>0.){
    float reach=min(bounds.x*1.35,distanceSum+trans*12000.);
    vec4 veil=localShower(ray,h,sunCos,reach);
    droplets=veil.a;
    colour=mix(colour,veil.rgb,droplets);
  }else `:''}if(rainFront>.001&&h<.40&&heightASL<baseHeight){
    vec2 cell=groundShower(ray*min(2050.,bounds.x));
    vec3 mist=rainDistanceColour(horizonColor,cell.x,cell.y);
    float belt=(1.-smoothstep(.012,.39,h))*smoothstep(-.075,.026,h);
    colour=mix(colour,mist,belt*(.32*rainfall+.52*cell.y));
  }
  if(charge>.001){
    // Let the wet air in front of the deck carry light from the actual
    // strike. The angle follows the world-space source during a pan.
    vec3 channel=flashPoint-origin;
    float align=clamp(dot(ray,normalize(channel)),0.,1.);
    float corona=pow(align,83.)+.32*pow(align,19.);
    colour+=vec3(.37,.47,1.)*corona/flashScale*(.27*charge+.15*discharge.z)*(.71+.29*rainfall);
  }
  // Primary bow in angular space about the antisolar direction. Falling
  // droplets are in front of the sky but behind opaque scene geometry.
  if(bow>.001&&sunCos<${layered?'-.57&&h>-.075':'-.69&&h>.0'}){
    float radius=acos(clamp(-sunCos,.0,1.));
    vec3 channel=(vec3(.736,.719,.701)-radius)*${layered?'58.':'69.'};
    vec3 spectrum=exp(-channel*channel);
    vec2 drops=cloudGrain((origin+ray*1050.+flow)*.00046,1.4);
    float column=.54+.53*smoothstep(.22,.62,drops.g);
    float visible=smoothstep(${layered?'-.056,.014':'0.,.072'},h)*bow*column*droplets${layered?'*.66':''};
    float inner=1.-smoothstep(.684,.734,radius);
    colour+=visible*(spectrum*vec3(.24,.182,.194)+vec3(.035,.035,.038)*inner);
    ${layered?`vec3 outer=(vec3(.876,.903,.929)-radius)*44.;
    colour+=visible*exp(-outer*outer)*vec3(.027,.021,.022);`:''}
  }
  if(mode==1)colour=vec3(1.-trans);
  if(mode==2)colour=vec3(weatherAt(origin+ray*800.+flow));
  // A grazing ray through a raised bank may exceed the finite range
  // of the reflection and history targets' half-float depth channel.
  ${matte?'depth=min(65504.,depth);':'float depth=min(65504.,distanceSum+trans*12000.*layerScale);'}
  return vec4(max(colour,vec3(0.)),depth);
}
${panorama?skyStars(true)+`
// Inverse of Three's equirectUv. UV zero addresses the first downloaded
// row on both backends. Radiance -Y writes the north pole first.
void main(){
  float az=(uvSky.x-.5)*6.28318530718;
  float elevation=(.5-stripe.x-uvSky.y*stripe.y)*3.14159265359;
  float ring=cos(elevation);
  vec3 ray=vec3(ring*cos(az),sin(elevation),ring*sin(az));
  vec4 sky=trace(ray);
  vec3 radiance=sky.rgb;
  if(night>.61)radiance+=visibleStars(sky,ray);
  gl_FragColor=vec4(radiance,1.);
}`:`void main(){
  vec2 screen=(uvSky+pixelSize*offset)*2.-1.;
  vec3 ray=normalize(mat3(cameraBasis)*vec3(screen*vec2(aspect,1.)*tanFov,-1.));
  gl_FragColor=trace(ray);
}`}`;
  return calm?withoutStorms(source):source;
}

// Everything only a storm, rain, snow, a tornado or a rainbow brings in.
// As constants they let a driver drop most of the source before it
// optimises the rest, which more than halves a Direct3D compile.
const stormInputs=['charge','discharge','bow','mode','rainfall','snowfall','rainFront','greenCast',
  'showerCell','stormAxis','stormTiming','vortexDisc','vortexTurn'];
function withoutStorms(source){
  const fixed=[];
  const rest=source.replace(/uniform (int|float|vec4) ([^;]+);/g,(line,type,list)=>{
    const names=list.split(',').map(name=>name.trim());
    const kept=names.filter(name=>!stormInputs.includes(name));
    if(kept.length===names.length)return line;
    for(const name of names)if(!kept.includes(name)){
      fixed.push(`const ${type} ${name}=${type==='int'?'0':type==='float'?'0.':name==='vortexDisc'?'vec4(0.,0.,1.,0.)':'vec4(0.)'};`);
    }
    return kept.length?`uniform ${type} ${kept.join(',')};`:'';
  });
  // The radius of the absent vortex divides, so it stays at one.
  // WGSL wants module constants ahead of the first function.
  return rest.replace('varying vec2 uvSky;\n',match=>match+fixed.join('\n')+'\n');
}
export const isCalm=uniforms=>stormInputs.every(name=>{
  const value=uniforms[name]?.value??0;
  // The axis and the age of a storm mean nothing without its weight.
  if(name==='stormAxis'||name==='vortexTurn')return true;
  if(name==='stormTiming')return value.y===0;
  if(name==='vortexDisc')return value.w===0;
  if(name==='showerCell')return value.z===0;
  return value.isVector4?value.lengthSq()===0:value===0;
});

export const traceClouds=makeCloudTrace();

// Keep the two expensive density functions out of each other's shader.
// Each variant is built on its first use and retains its own bindings.
export function createCloudPass(scene,makePass,uniforms,source,name){
  const variants=[],compiled=[];
  let current;
  const indexOf=(layered,forms,attenuated,calm,raised)=>forms*16+(raised?8:0)+(calm?4:0)+(layered?2:0)+(attenuated?1:0);
  function describe(layered,forms,attenuated,calm,raised){
    const pass=name+(layered?'Layers':'')+(forms?'Forms'+forms:raised?'Raised':'')+(attenuated?'Attenuated':'')+(calm?'Calm':'');
    return {pass,source:source(layered,forms,attenuated,calm,raised)};
  }
  function passFor(layered,forms,attenuated,calm,raised){
    const i=indexOf(layered,forms,attenuated,calm,raised);
    if(!variants[i]){
      const stage=describe(layered,forms,attenuated,calm,raised);
      variants[i]=makePass(uniforms,stage.source,quadShader,stage.pass);
    }
    return variants[i];
  }
  return {
    describe,
    // Hand a variant to the driver ahead of its first use. The compile
    // callback receives a scene of its own.
    compile(layered,forms,attenuated,calm,compile,raised=forms>0){
      const index=indexOf(layered,forms,attenuated,calm,raised);
      return compiled[index]??=(async()=>{
        const pass=passFor(layered,forms,attenuated,calm,raised);
        if(pass===current)return;
        const stage=new Scene();
        stage.add(pass);
        await compile(stage);
      })().catch(error=>{compiled[index]=null;throw error});
    },
    select(layered,forms=0,attenuated=false,calm=false,raised=forms>0){
      const next=passFor(layered,forms,attenuated,calm,raised);
      if(current===next)return;
      current?.removeFromParent();
      scene.add(next);
      current=next;
    },
    dispose(){
      for(const pass of variants)if(pass){
        pass.removeFromParent();pass.geometry.dispose();pass.material.dispose();
      }
    }
  };
}
