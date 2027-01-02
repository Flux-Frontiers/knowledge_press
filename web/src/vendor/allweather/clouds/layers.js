import {earth} from '../weather/optics.js';

// The same low bank, cellular updrafts and gap are sampled by the view,
// the light march and the shadow map. All coordinates here are in metres.
// strata = development, alignment, shelf strength, relative spatial frequency
// aloft  = across.xz, cirrus, altocumulus
export const layers=raised=>/*glsl*/`
uniform vec4 strata,aloft,drySlot,showerCell;
uniform float midCover,greenCast;
vec2 layerAxes(vec2 p){
  return vec2(dot(p,aloft.xy),p.x*aloft.y-p.y*aloft.x);
}
vec2 cellPoint(vec2 p,vec4 cell){
  return layerAxes(p-cell.xy)*cell.zw;
}
float showerSource(vec2 p){
  vec2 q=cellPoint(p,showerCell);
  return 1.-smoothstep(.16,1.,dot(q,q));
}
float cloudVolume(vec3 p,float h,float level,bool fine,float swell){
  // Without a shelf the foot cannot reach the first 4% (bounds below).
  if(h<(strata.z>0.?0.:.04)||h>1.||cloud<.001)return 0.;
  float stretch=1.-1./layerScale;
  float growth=strata.x,rows=strata.y,bank=strata.z;
  vec3 adv=p+flow+fieldBias;
  vec2 lane=layerAxes(adv.xz)*strata.w;
  // A slow horizontal modulation breaks the cloud streets into families.
  vec2 air=cloudGrain(vec3(lane.x*.00029,lane.y*.00017,adv.y*.00014),0.);
  float shear=(air.g-.5)*113.+h*(updraft.x+54.);
  float across=lane.x+shear;
  float along=lane.y+74.*(air.r-.5)+h*updraft.z;
  float height=h*(layerDepth/layerScale);
  vec3 q=vec3(across,along,height+flow.y);
  vec2 bend=cloudGrain(q*vec3(.00089,.00052,.00063)+.17,0.);
  float belt=rows*(bend.g-.5);
  q+=vec3(bend.r-.49,bend.g-.5,0.)*51.;
  // As the field grows taller its feeding column tilts less than
  // its billows. Keep the raised crowns attached to their own base.
  vec2 stem=mix(q.xy,lane,.77*stretch);
  vec2 roots=cloudGrain(vec3(stem*vec2(.00061,.00067-.00017*rows),.267+flow.y*.0008),level*.55);
  float moisture=.57*(roots.g-.49)+.44*(roots.r-.47)+.25*(air.g-.49)+.31*belt;
  float supply=moisture+.69*(cloud-.43);
  float base=.127+.043*(bend.g-.49)+.029*(air.r-.48);
  float tower=.051+growth*.177+(.143+1.23*growth)*max(0.,moisture);
  float u=(h-base)/max(.08,tower);
  // Even the largest RG8 billow and erosion cannot bridge these gaps.
  // Maximum relief is .2972. It lifts the foot by .0203, with another
  // .0227 from the shred term and .008 from the condensation ramp.
  float core=supply-.118+.088*u-.251*u*u;
  float dry=(1.-bank)*(1.-smoothstep(-.052,.124,core));
  float erosion=stretch*(.004+.103*h-.175*(roots.g-.5)+.08*(bend.g-air.g)+.083*dry);
  float reliefGain=(.54+.89*h)*(1.-.29*stretch);
  // A remnant adds at most .1275 + .31*bank before evaporation.
  // Subtracting erosion adds at most .1635*stretch back to it.
  bool scudPossible=drySlot.z>0.&&.13+.31*bank+swell-.5*stretch>=-.11;
  if(bank<=0.&&showerCell.z<=0.&&
     (h<base-.051||(!scudPossible&&core+swell-erosion+.298*reliefGain<-.11)))return 0.;
  vec2 heads=cloudGrain(q*vec3(.00211,.00187,.00247)+vec3(.47,.13,.61),level*.83);
  float relief=.36*(heads.r-.48)+.22*(heads.g-.5);
  float mass=core+relief*reliefGain;
  float foot=h-base+.068*relief;
  float feed=0.;
  float reach=0.;
  if(showerCell.z>0.){
    vec2 uv=cellPoint(p.xz,showerCell);
    reach=dot(uv,uv);
    feed=1.-smoothstep(.25,2.54,reach);
    // Lifting a finite moisture source can produce a single tall
    // cumulus even before the first drops reach the ground.
    float rise=(h-base)/(.122+.76*growth);
    vec2 tilt=uv+vec2(.47*(bend.g-.5)+.26*rise,.42*(air.r-.48)-.19*rise);
    float plume=.379-.418*dot(tilt,tilt)-.46*rise*rise+.135*rise;
    float puff=.47*(bend.r-.5)+.4*(roots.g-.5)+relief*(.84+1.4*h);
    float apron=.12-.143*reach+.28*(roots.r-.47)+.4*(bend.g-.46)-.78*abs(h-.211);
    mass=max(mass,max(plume+puff,apron)-.74*bank);
  }
  if(bank>.0){
    // A broad stratiform layer with a curling leading lip and a deeper
    // convective mass above the supply of the local shower.
    float edge=0.,arc=0.;
    if(showerCell.z>0.){
      arc=sqrt(reach+.01)-1.08+.31*(bend.g-.5)+.086*sin(15.*h);
      edge=1.-smoothstep(.0,.56,abs(arc));
    }
    float curl=.48*(air.g-.5)+.32*(bend.g-.46)+.24*(bend.r-.5)+.39*relief;
    float under=.216-.104*feed-.095*edge+.41*curl+.18*(air.r-.52);
    float span=.167+.233*growth+.188*feed;
    float t=(h-under)/span;
    float cover=.151+.53*(cloud-.61)+curl+.19*feed+.071*edge-.67*(t-.42)*(t-.42);
    if(showerCell.z>0.)cover-=.43*smoothstep(1.3,4.9,sqrt(reach));
    cover-=.48*(1.-bank);
    mass-=.389*bank;
    float gather=smoothstep(-.08,.044,cover-mass);
    foot=mix(foot,h-under+.027*relief,gather);
    mass=max(mass,cover);
    if(showerCell.z>0.&&bank>.45&&abs(arc)<.73){
      // Cold air at the moving boundary lifts a broken roll below the
      // deck. Its leading face curls back into the parent cloud.
      float curlHeight=h-.136+.054*(air.g-.52)-.082*arc;
      float rim=arc-.16+.17*sin(12.*h+1.6*bend.g);
      float roll=.228-1.83*rim*rim-7.9*curlHeight*curlHeight;
      roll+=.71*relief+.29*(bend.r-.483)+.26*(bend.g-.48)-.66*(1.-bank);
      float fringe=smoothstep(-.07,.049,roll-mass);
      foot=mix(foot,h-.029+.12*relief+.04*(heads.r-.5),fringe);
      mass=max(mass,roll);
    }
  }
  if(drySlot.z>0.){
    // Sloping dry air cuts through the whole bank. Its broken rim
    // filters the actual sunlight rays, including those hitting terrain.
    vec2 gap=cellPoint(p.xz,drySlot);
    // Keep an open corridor under a high broken ceiling. The tilted
    // edges still cast shadows into the gap.
    float gapCore=dot(gap,gap);
    gap.y-=(h-.16)*layerDepth*2.35*drySlot.w;
    gap.x+=.52*(bend.g-.5)+.56*(air.r-.5);
    gap.y+=.84*(bend.r-.5)+.43*(air.g-.5)-.27*gap.x;
    float ragged=1.15*(bend.r-.47)+.78*(heads.g-.49)+.54*(air.g-.52);
    float opening=1.-smoothstep(.04,1.71,dot(gap,gap)+ragged);
    opening=max(opening,(1.-smoothstep(.24,1.08,gapCore))*stretch);
    mass-=opening*(.379+.21*growth+.32*stretch);
    if(opening>.0&&scudPossible){
      // Narrow streamers crossing an opening split the sunlight below.
      vec2 scud=cloudGrain(q*vec3(.00317,.00123,.00536)+.41,.4+level*.38);
      float rift=.37*(scud.g-.48)+.19*(scud.r-.51)+.25*(bend.g-.5);
      float remnant=rift+.027-1.42*abs(h-.285-.089*(heads.r-.5))-.31*(1.-bank);
      mass=max(mass,remnant-.36*(1.-opening)-.67*stretch);
    }
  }
  mass-=erosion;
  mass+=swell-.51*(1.-smoothstep(.0,.21,cloud));
  if(mass<-.11||foot<-.032)return 0.;
  // At worst the shred removes .1922 * 1.65 from mass and .1922 * .33
  // from the foot. Skip it where both ramps will remain saturated.
  if(fine&&level<4.6&&(mass<.447||foot<.109)){
    // Erode lobes in a separate, advected coordinate frame. Thin
    // edges fray, while the undersides of small fair cells stay flat.
    vec3 fold=q+vec3(heads.g,heads.r,bend.g)*46.;
    vec2 grit=cloudGrain(fold/202.+.19,${raised?'max(level*.64+.05,level*1.83-2.31)':'level*.64+.05'});
    vec2 eddy=cloudGrain((fold.zxy+12.*grit.g+flow.zxy*.067)/69.,level+.16);
    float grain=.086*(eddy.r-.48)+.044*(eddy.g-.5);
    float shred=.17*(grit.r-.47)+.098*(grit.g-.5)+grain${raised?'*(.32+.68*smoothstep(-.03,.12,mass))':''};
    mass+=shred*(.84+.81*h-.26*bank-.196*stretch);
    mass+=stretch*(.008+.11*shred);
    foot+=shred*(.11+.22*bank);
  }
  return ${raised?'smoothstep(-.011,.115-.028*stretch,mass)':'smoothstep(-.019,.129,mass)'}*smoothstep(-.008,.022+.023*bank,foot)*(1.-smoothstep(.88,1.,h));
}
`;

// Two thin, independently drifting layers above the marched volume.
// The projected filter footprint widens on grazing rays and small targets.
// Convolution of two Henyey-Greenstein lobes multiplies their mean
// cosines. Use water droplets on the sheet and haze on the return path.
const reScatter=.85*earth.g;
export const upperLayers=/*glsl*/`
uniform vec3 middleBeam;
uniform mat3 midPaths;
uniform float sheetDepth;
// At sunset the distant, sunward part of a sheet may still be lit
// above the shadow. Its excess radiance reaches the near air from a
// low band of sky (0-10 degrees, about .087 of the full sphere).
vec3 sheetGlow(float h,float mu){
  if(sheetDepth<=0.)return vec3(0.);
  vec2 area=vec2(.65*aloft.w,.22*aloft.z);
  vec3 remote=area.x*max(vec3(0.),midPaths[1]-middleBeam)
    +area.y*max(vec3(0.),icePaths[1]-iceBeam);
  float q=inversesqrt(${1+reScatter**2}-${2*reScatter}*mu);
  float phase=${1-reScatter**2}*q*q*q;
  float path=sheetDepth*inversesqrt(h*h+.00026);
  // Probability of two or more events. The direct and forward terms
  // are already present in the sheet-to-eye transfer.
  float scatter=1.-(1.+path)*exp(-path);
  return scatter*(.087*phase*remote+1.5*(area.x+area.y)*skyDiffuse);
}
// RGB is premultiplied light, W is the fraction transmitted. A sample
// can be in front of both sheets, between them or behind both.
mat4 upperSky(vec3 background,vec3 ray,float rise,float mu,float pixelAngle){
  vec4 iceLight=vec4(0.,0.,0.,1.),midLight=iceLight;
  float stretch=1.-1./layerScale;
  // Stretch the ice deck further than the middle layer. Preserve the
  // angular scale of its wind streaks while breaking up parallel lines.
  float middle=sheetHeights.x;
  float iceHeight=sheetHeights.y;
  if((rise<=0.&&heightASL<=middle)||(rise>=0.&&heightASL>=iceHeight))
    return mat4(vec4(background,1.),iceLight,midLight,vec4(1.e7));
  float h=abs(rise);
  float elevation=dot(solarDir,skyAxis);
  float facing=max(.0,mu);
  float daylight=smoothstep(-.144,.057,elevation);
  float dusk=smoothstep(-.145,-.057,elevation)*(1.-smoothstep(.026,.191,elevation));
  float blueHour=1.-smoothstep(-.079,-.016,elevation);
  // A clear gap transmits the sky unchanged, even at civil twilight.
  float reach=pow(facing,4.);
  float low=exp(-h*5.4);
  float bright=pow(facing,38.);
  vec3 col=background;
  float highLight=pow(.5+.5*mu,3.);
  float filterWidth=clamp(pixelAngle*128.,.13,1.6);
  float iceAt=1.e7,midAt=1.e7;
  if(aloft.z>.0)iceAt=sheetDistance(rise,iceHeight);
  if(iceAt>0.&&iceAt<1.e7){
    float distance=iceAt;
    vec2 uv=layerAxes(origin.xz+ray.xz*distance+flow.xz*2.37)*(1550./iceHeight);
    vec3 warp=vec3(uv*.000106,flow.y*.00024+.137);
    vec2 bend=cloudGrain(warp,0.);
    vec3 fibre=vec3(uv.x*.00061,uv.y*(.000169+.000115*stretch),warp.z+.074*bend.g);
    fibre.x+=.26*bend.g+.16*bend.r;
    fibre.y+=stretch*(.2*bend.r+.17*bend.g);
    fibre.z+=stretch*(.32*bend.g+.12*bend.r);
    vec2 longWave=cloudGrain(fibre,.12);
    float blur=clamp(log2(1.+distance*(1550./iceHeight)*filterWidth*.0011),.01,2.7);
    vec3 brush=fibre*vec3(4.1+2.6*stretch,1.82+2.8*stretch,2.33)+(.04+.29*stretch)*longWave.g;
    vec2 wisp=cloudGrain(brush,blur*(.69-.57*stretch));
    float veil=.33*bend.g+.41*longWave.g+.18*wisp.g+.08*wisp.r;
    veil+=stretch*(.137*(wisp.g-longWave.g)+.12*(wisp.r-longWave.g)+.01);
    veil+=stretch*(.32*(bend.r-.54)+.21*(longWave.r-.55));
    float ice=smoothstep(.57-.23*aloft.z,.81-.12*aloft.z,veil);
    vec3 direct=sheetSun(iceBeam,icePaths,iceHeight,distance,mu,0.);
    vec3 lit=skyDiffuse+direct*(1.15+.72*highLight+bright)+vec3(.014,.02,.05)*night;
    lit=throughAir(background,lit,icePaths[2],iceHeight,distance);
    float opacity=ice*aloft.z*(.33+.36*bend.g)*smoothstep(.016,.17,h);
    iceLight=vec4(lit*opacity,1.-opacity);
  }else iceAt=1.e7;
  if(aloft.w>.0||midCover>.0)midAt=sheetDistance(rise,middle);
  if(midAt>0.&&midAt<1.e7){
    float distance=midAt;
    vec2 uv=layerAxes(origin.xz+ray.xz*distance+flow.xz*1.52)*(1050./middle);
    vec3 band=vec3(uv.x*.00036,uv.y*.000185,.61+flow.y*.00037);
    vec2 curl=cloudGrain(band,0.);
    vec2 warp=cloudGrain(band*2.7+.17*curl.r,0.);
    vec3 q=vec3(uv.x*.00254,uv.y*.00232,.23+curl.g*.13);
    q+=vec3(curl.g-.49,warp.g-.51,curl.r-.5)*.381;
    float blur=clamp(log2(1.+distance*(1050./middle)*filterWidth*.00142),.03,3.);
    vec2 flock=cloudGrain(q,blur*.32);
    vec2 grain=cloudGrain(q.zxy*vec3(1.73,3.8,2.64)+.11*flock.g,blur*.74);
    float width=.17*curl.g+.24*warp.g+.28*flock.r+.16*flock.g+.15*grain.r;
    float lay=smoothstep(.596-.23*aloft.w,.809-.193*aloft.w,width);
    float crown=smoothstep(.32,.68,.33*warp.r+.41*flock.r+.26*grain.r);
    float rim=(1.-lay)*(.51+.49*crown);
    float back=pow(facing,8.);
    // Corrugated tops and troughs enter the shadow at different times.
    float relief=.23*(.7*crown+.3*warp.g-.5);
    vec3 direct=sheetSun(middleBeam,midPaths,middle,distance,mu,relief);
    vec3 top=skyDiffuse+direct*(1.15+.72*highLight)+vec3(.014,.02,.05)*night;
    float lobe=inversesqrt(1.4489-1.34*mu);
    vec3 underside=skyDiffuse+direct*(.92+.19*lobe*lobe*lobe)+vec3(.014,.02,.05)*night;
    vec3 lit=top*(.533+.6*crown+rim*(.52+.5*back));
    lit+=direct*strata.z*pow(facing,22.)*1.8*(.41+rim);
    vec3 shade=skyDiffuse*(.62+.38*low)+vec3(.012,.017,.041)*night;
    vec3 sunlit=underside*(.45+.37*crown+.68*rim);
    float exposed=smoothstep(.16,.88,low*.56+.53*highLight+.77*(warp.g-.58)-h*.61+.11*grain.g+.23*blueHour);
    lit=mix(lit,mix(shade,sunlit,exposed),dusk);
    float cover=lay*aloft.w*.96*smoothstep(.009,.108,h);
    lit=throughAir(background,lit,midPaths[2],middle,distance);
    midLight=vec4(lit*cover,1.-cover);
    if(midCover>.0){
      // When cells merge, a broader, flatter sheet obscures the blue
      // gaps. Its underside receives diffuse light from the whole vault.
      float weight=.48*curl.g+.27*warp.g+.16*curl.r+.09*grain.r;
      float layer=smoothstep(.67-.61*midCover,.93-.65*midCover,weight);
      float pearl=.36+.67*(1.-weight)+.21*flock.r;
      vec3 grey=skyDiffuse*(.6+.75*pearl*pearl)+direct*(.54*pearl*pearl);
      grey+=direct*pow(facing,14.)*(.67+1.26*rim);
      vec3 sheet=grey+vec3(.012,.017,.041)*night;
      sheet=throughAir(background,sheet,midPaths[2],middle,distance);
      midLight=mix(midLight,vec4(sheet,0.),layer*midCover);
    }
  }else midAt=1.e7;
  vec4 first=midLight,last=iceLight;
  if(iceAt<midAt){first=iceLight;last=midLight;}
  vec4 both=vec4(first.rgb+first.a*last.rgb,first.a*last.a);
  vec4 distances=vec4(min(iceAt,midAt),max(iceAt,midAt),0.,0.);
  if(rise<0.)return mat4(vec4(background*both.a+both.rgb,1.),first,both,distances);
  col=col*both.a+both.rgb;
  if(greenCast>0.){
    // Sunlight that has crossed kilometres of water and ice keeps its
    // green. It fills the gap between the storm and the horizon.
    float grey=dot(col,vec3(.25,.6,.15));
    vec3 murk=grey*vec3(.86,1.06,.83)*(.78+.2*low);
    col=mix(col,murk,greenCast*daylight*(1.-.55*smoothstep(.12,.7,h)));
  }
  float moisture=strata.z*smoothstep(.37,.69,cloud);
  float path=moisture*(1.-smoothstep(.10,.39,h));
  // The illuminated rain skirt sees the same low sun as the bank.
  vec3 skirt=.85*skyDiffuse+broadBeam+1.5*baseBeam;
  vec3 hazeColour=mix(vec3(.17,.218,.268),skirt,dusk*reach);
  col=mix(col,hazeColour*daylight+vec3(.013,.023,.042)*night,.79*path);
  return mat4(vec4(col,1.),first,both,distances);
}
`;
